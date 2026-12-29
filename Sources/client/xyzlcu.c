// xyzlcu 的轻量客户端：把命令转发给守护进程（~/.xyzlcu/sock）并打印回复。
// 没有 AppKit / ScreenCaptureKit，启动只要 1～2 毫秒；守护进程不在、版本不一致、或者是不该转发的命令时，
// 直接 execv 同目录下的 xyzlcu-core（同一个进程号，权限归属不变）。
// 协议见 Sources/xyzlcu/main.swift 的「守护进程」一节。
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <libgen.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#define VERSION "2.0.0-dev.2026122901"
#define REQUEST_MAX (16U * 1024U * 1024U)
#define REPLY_MAX (128U * 1024U * 1024U)
// 和 main.swift 里的 forwardedEnv 保持一致
static const char *FORWARDED_ENV[] = {"XYZLCU_EVENTS_HEALTH", "XYZLCU_TAP_THRESHOLD_MS", "XYZLCU_TYPE_VIA", "XYZLCU_KEY_VIA",
                                      "XYZLCU_PROBE", "XYZLCU_PNG", "XYZLCU_PNG_LEVEL", "XYZLCU_BACKGROUND", "XYZLCU_CLICK_HOLD", "XYZLCU_DELAY", "XYZLCU_BATCH_TIMEOUT_MS", "XYZLCU_COMMAND_TIMEOUT_MS", "XYZLCU_READ_ISOLATION_MS", "XYZLCU_CURSOR_HIGHLIGHT", "XYZLCU_KEYBOARD_HIGHLIGHT", "XYZLCU_SPEED",
                                      "XYZLCU_OVERLAY_IN_CAPTURE", "XYZLCU_TAKEOVER_GUARD", "XYZLCU_TAKEOVER_PX", "XYZLCU_LOOP_BREAKER", "XYZLCU_MODE", NULL};

static char **g_argv;

static void exec_core(void) {
    char core[PATH_MAX];
    const char *o = getenv("XYZLCU_CORE");
    if (o && *o) {
        snprintf(core, sizeof core, "%s", o);
    } else {
        char exe[PATH_MAX], real[PATH_MAX];
        uint32_t n = sizeof exe;
        if (_NSGetExecutablePath(exe, &n) != 0 || !realpath(exe, real)) { fprintf(stderr, "error: 找不到自身路径\n"); exit(1); }
        snprintf(core, sizeof core, "%s/xyzlcu-core", dirname(real));
    }
    g_argv[0] = core;
    execv(core, g_argv);
    fprintf(stderr, "error: 无法执行 %s: %s\n", core, strerror(errno));
    exit(127);
}

// ---------- 小缓冲 ----------
typedef struct { char *p; size_t n, cap; } buf_t;
static void bput(buf_t *b, const void *d, size_t n) {
    if (b->n + n + 1 > b->cap) {
        size_t c = b->cap ? b->cap : 4096;
        while (c < b->n + n + 1) c *= 2;
        b->p = realloc(b->p, c); if (!b->p) { perror("realloc"); exit(1); }
        b->cap = c;
    }
    memcpy(b->p + b->n, d, n); b->n += n; b->p[b->n] = 0;
}
static void bstr(buf_t *b, const char *s) { bput(b, s, strlen(s)); }
static void bjson(buf_t *b, const char *s) {   // JSON 字符串（UTF-8 原样，转义引号、反斜杠和控制字符）
    bput(b, "\"", 1);
    for (const unsigned char *c = (const unsigned char *)s; *c; c++) {
        char e[8];
        switch (*c) {
        case '"': bput(b, "\\\"", 2); break;
        case '\\': bput(b, "\\\\", 2); break;
        case '\n': bput(b, "\\n", 2); break;
        case '\r': bput(b, "\\r", 2); break;
        case '\t': bput(b, "\\t", 2); break;
        default:
            if (*c < 0x20) { snprintf(e, sizeof e, "\\u%04x", *c); bput(b, e, 6); }
            else bput(b, c, 1);
        }
    }
    bput(b, "\"", 1);
}

// ---------- 连接（守护进程正在启动时等它） ----------
static int connect_once(const char *path) {
    struct sockaddr_un a; memset(&a, 0, sizeof a); a.sun_family = AF_UNIX;
    if (strlen(path) >= sizeof a.sun_path) return -1;
    strcpy(a.sun_path, path);
    int fd = socket(AF_UNIX, SOCK_STREAM, 0); if (fd < 0) return -1;
    if (connect(fd, (struct sockaddr *)&a, sizeof a) != 0) { close(fd); return -1; }
    int one = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
    return fd;
}
static int lock_held(const char *path) {
    char lp[PATH_MAX]; snprintf(lp, sizeof lp, "%s.lock", path);
    int fd = open(lp, O_RDONLY); if (fd < 0) return 0;
    struct flock fl; memset(&fl, 0, sizeof fl); fl.l_type = F_WRLCK; fl.l_whence = SEEK_SET;
    int held = fcntl(fd, F_GETLK, &fl) == 0 && fl.l_type != F_UNLCK;
    close(fd); return held;
}
static int connect_waiting(const char *path) {
    int fd = connect_once(path); if (fd >= 0) return fd;
    if (!lock_held(path)) return -1;
    const char *w = getenv("XYZLCU_CONNECT_WAIT_MS");
    long ms = w && *w ? atol(w) : 3000;
    struct timespec t0; clock_gettime(CLOCK_MONOTONIC, &t0);
    for (;;) {
        usleep(5000);
        if ((fd = connect_once(path)) >= 0) return fd;
        if (!lock_held(path)) return -1;
        struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
        if ((t.tv_sec - t0.tv_sec) * 1000 + (t.tv_nsec - t0.tv_nsec) / 1000000 > ms) return -1;
    }
}

static int write_all(int fd, const char *p, size_t n) {
    while (n) { ssize_t k = write(fd, p, n); if (k <= 0) return -1; p += k; n -= (size_t)k; }
    return 0;
}
// Connected-socket budget; not a cancellation of an action already sent.
static int64_t monotonic_ms(void) {
    struct timespec t;
    if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return -1;
    return (int64_t)t.tv_sec * 1000 + t.tv_nsec / 1000000;
}
static int transport_timeout(void) {
    const char *raw = getenv("XYZLCU_SOCKET_TIMEOUT_MS");
    if (!raw || !*raw) return 120000;
    char *end; errno = 0; long n = strtol(raw, &end, 10);
    return !errno && !*end && n >= 100 && n <= 120000 ? (int)n : 120000;
}
static int socket_ready(int fd, short events, int64_t deadline) {
    for (;;) {
        int64_t now = monotonic_ms();
        if (now < 0 || now >= deadline) return 0;
        struct pollfd p = { .fd = fd, .events = events };
        int n = poll(&p, 1, (int)(deadline - now));
        if (n < 0 && errno == EINTR) continue;
        return n > 0 && monotonic_ms() < deadline &&
               !(p.revents & (POLLERR | POLLNVAL)) && (p.revents & (events | POLLHUP));
    }
}
static int socket_write(int fd, const char *p, size_t n, int64_t deadline) {
    while (n) {
        if (!socket_ready(fd, POLLOUT, deadline)) return -1;
        ssize_t k = write(fd, p, n);
        if (k < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)) continue;
        if (k <= 0) return -1;
        p += k; n -= (size_t)k;
    }
    return 0;
}
// Accept only the complete known mismatch object, never a substring embedded
// in arbitrary or truncated data. Keys may be in any order.
static void skip_ws(const char **p) {
    while (**p == ' ' || **p == '\t' || **p == '\r' || **p == '\n') ++*p;
}
static int take(const char **p, const char *token) {
    skip_ws(p); size_t n = strlen(token);
    if (strncmp(*p, token, n)) return 0;
    *p += n; return 1;
}
static int mismatch_reply(const char *p, size_t n) {
    if (!p || n > 4096 || strlen(p) != n || !take(&p, "{")) return 0;
    unsigned seen = 0;
    for (;;) {
        unsigned bit = 0;
        if (take(&p, "\"code\"")) {
            bit = 1; if (!take(&p, ":") || !take(&p, "98")) return 0;
        } else if (take(&p, "\"err\"")) {
            bit = 2; if (!take(&p, ":") || !take(&p, "\"version mismatch\"")) return 0;
        } else if (take(&p, "\"version\"")) {
            bit = 4; if (!take(&p, ":") || !take(&p, "\"")) return 0;
            const char *version_start = p;
            size_t length = 0;
            while ((*p >= '0' && *p <= '9') || (*p >= 'a' && *p <= 'z') ||
                   (*p >= 'A' && *p <= 'Z') || *p == '.' || *p == '-' || *p == '+') {
                ++p; ++length; if (length > 128) return 0;
            }
            if (!length || *p++ != '"' ||
                (length == sizeof(VERSION) - 1 && !memcmp(version_start, VERSION, length))) return 0;
        } else return 0;
        if (seen & bit) return 0;
        seen |= bit;
        if (take(&p, "}")) { skip_ws(&p); return seen == 7 && !*p; }
        if (!take(&p, ",")) return 0;
    }
}
static uint32_t be32(const unsigned char *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }

static int read_isolation_unavailable(void) {
    fputs("{\"ok\":false,\"code\":\"READ_ISOLATION_UNAVAILABLE\",\"error\":\"Explicit isolation requires a current daemon; no local fallback.\",\"globalEventsCreated\":0,\"globalEventsPosted\":0}\n", stdout);
    fputs("error: READ_ISOLATION_UNAVAILABLE; no local fallback.\n", stderr);
    return 6;
}

int main(int argc, char **argv) {
    g_argv = argv;
    if (argc == 2 && strcmp(argv[1], "--client-version") == 0) {
        printf("xyzlcu-client %s\n", VERSION);
        return 0;
    }
    int verb_index = 1;
    while (verb_index < argc && (!strcmp(argv[verb_index], "--hold") || !strcmp(argv[verb_index], "--delay") || !strcmp(argv[verb_index], "--speed"))) verb_index += 2;
    const char *verb = verb_index < argc ? argv[verb_index] : "";
    const int isolate = getenv("XYZLCU_READ_ISOLATION_MS") != NULL &&
        (!strcmp(verb, "wait-text") || !strcmp(verb, "find") || !strcmp(verb, "value") || !strcmp(verb, "wait"));
    const char *daemonSetting = getenv("XYZLCU_DAEMON");
    if (isolate && (getenv("XYZLCU_SESSION") != NULL || (daemonSetting && strcmp(daemonSetting, "0") == 0)))
        return read_isolation_unavailable();
    if (argc >= 2 && (!strcmp(argv[1], "schedule") || !strcmp(argv[1], "schedule-serve") || !strcmp(argv[1], "schedule-service") || !strcmp(argv[1], "schedule-status") || !strcmp(argv[1], "schedule-history") || !strcmp(argv[1], "schedule-recover") || !strcmp(argv[1], "schedule-watch") || !strcmp(argv[1], "schedule-cancel") || !strcmp(argv[1], "schedule-archive") || !strcmp(argv[1], "schedule-archive-history"))) { unsetenv("XYZLCU_CORE"); exec_core(); }
    // Named agents use the adjacent core and their independent MCP process.
    // Never forward a named request to a shared or old daemon.
    if (getenv("XYZLCU_SESSION") != NULL) { unsetenv("XYZLCU_CORE"); exec_core(); }
    // Proof/session descriptors are process local. Protocol 2 cannot transfer
    // or authenticate them. Never forward them, retry, or consult an override.
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--assurance") == 0 || strcmp(argv[i], "--consumer") == 0 || strcmp(argv[i], "--request-fd") == 0 ||
            strcmp(argv[i], "--proof-protocol") == 0 || strcmp(argv[i], "--hmac-key-fd") == 0) {
            unsetenv("XYZLCU_CORE"); exec_core();
        }
    }
    // Identity diagnostics and catalog options must also execute the adjacent
    // core, even when daemon forwarding is disabled or an override is set.
    if (argc >= 2) {
        static const char *identity[] = {"capabilities", "identity-observe", "identity-check", "open-app", "bind-window", NULL};
        for (int i = 0; identity[i]; i++) {
            if (strcmp(argv[1], identity[i]) == 0) { unsetenv("XYZLCU_CORE"); exec_core(); }
        }
        if (strcmp(argv[1], "windows") == 0) {
            for (int i = 2; i < argc; i++) {
                if (strcmp(argv[i], "--thumbnails") == 0 || strcmp(argv[i], "--show-all") == 0) {
                    unsetenv("XYZLCU_CORE"); exec_core();
                }
            }
        }
    }
    const char *d = getenv("XYZLCU_DAEMON");
    if (argc < 2 || (d && strcmp(d, "0") == 0)) exec_core();
    const char *cmd = argv[1];
    // 帮助、长时间运行的录制 / 回放、守护进程本身和 MCP 服务器总是由主程序执行
    static const char *local[] = {"help", "-h", "--help", "record", "replay", "serve", "mcp", "mcp-config", "selftest", "doctor", "update", "upgrade", "cache", NULL};
    for (int i = 0; local[i]; i++) if (strcmp(cmd, local[i]) == 0) exec_core();

    char path[PATH_MAX];
    const char *sp = getenv("XYZLCU_SOCKET");
    if (sp && *sp) snprintf(path, sizeof path, "%s", sp);
    else { const char *h = getenv("HOME"); if (!h) { if (isolate) return read_isolation_unavailable(); exec_core(); } snprintf(path, sizeof path, "%s/.xyzlcu/sock", h); }

    int fd = connect_waiting(path);
    if (fd < 0) {
        if (isolate) return read_isolation_unavailable();
        if (d && strcmp(d, "1") == 0) { fprintf(stderr, "error: 守护进程没有运行（先执行 xyzlcu serve --background）\n"); return 5; }
        exec_core();
    }

    buf_t req = {0};
    bstr(&req, "{\"v\":\"" VERSION "\",\"proto\":2,\"argv\":[");
    for (int i = 1; i < argc; i++) { if (i > 1) bstr(&req, ","); bjson(&req, argv[i]); }
    bstr(&req, "],\"cwd\":");
    char cwd[PATH_MAX]; bjson(&req, getcwd(cwd, sizeof cwd) ? cwd : "/");
    const char *dl = getenv("XYZLCU_DELAY");
    if (dl && *dl) { char *end; long v = strtol(dl, &end, 10); if (!*end) { char t[32]; snprintf(t, sizeof t, ",\"delay\":%ld", v); bstr(&req, t); } }
    bstr(&req, ",\"env\":{");
    int first = 1;
    for (int i = 0; FORWARDED_ENV[i]; i++) {
        const char *v = getenv(FORWARDED_ENV[i]); if (!v) continue;
        if (!first) bstr(&req, ","); first = 0;
        bjson(&req, FORWARDED_ENV[i]); bstr(&req, ":"); bjson(&req, v);
    }
    bstr(&req, "}");
    buf_t in = {0};
    if (strcmp(cmd, "batch") == 0) {   // batch 没给脚本文件时从标准输入读
        int hasFile = 0;
        for (int i = 2; i < argc; i++) {
            if (strcmp(argv[i], "--continue-on-error") == 0) continue;
            if (strcmp(argv[i], "--delay") == 0 || strcmp(argv[i], "--speed") == 0) { i++; continue; }
            // -c/--command 内联步骤：脚本在参数里，不读标准输入
            if (strcmp(argv[i], "-c") == 0 || strcmp(argv[i], "--command") == 0) { hasFile = 1; i++; continue; }
            if (strncmp(argv[i], "--command=", 10) == 0) { hasFile = 1; continue; }
            hasFile = 1;
        }
        if (!hasFile) {
            char tmp[65536]; ssize_t k;
            while ((k = read(0, tmp, sizeof tmp)) > 0) bput(&in, tmp, (size_t)k);
            bstr(&req, ",\"stdin\":"); bjson(&req, in.p ? in.p : "");
        }
    }
    int64_t start = monotonic_ms();
    if (start < 0) { close(fd); return 4; }
    int64_t deadline = start + transport_timeout();
    char wireDeadline[80];
    snprintf(wireDeadline, sizeof wireDeadline, ",\"deadlineMonotonicMs\":%lld}", (long long)deadline);
    bstr(&req, wireDeadline);
    int flags = fcntl(fd, F_GETFL);
    if (req.n > REQUEST_MAX || flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        close(fd); fprintf(stderr, "error: daemon request budget or socket setup failed; no request sent\n"); return 4;
    }
    if (socket_write(fd, req.p, req.n, deadline) != 0 || shutdown(fd, SHUT_WR) != 0) {
        close(fd); goto uncertain;
    }
    buf_t r = {0};
    char tmp[65536]; ssize_t k;
    for (;;) {
        if (!socket_ready(fd, POLLIN, deadline)) { close(fd); goto uncertain; }
        k = read(fd, tmp, sizeof tmp);
        if (k < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)) continue;
        if (k == 0) break;
        if (k < 0 || (size_t)k > REPLY_MAX - r.n) { close(fd); goto uncertain; }
        bput(&r, tmp, (size_t)k);
    }
    close(fd);
    const unsigned char *p = (const unsigned char *)r.p;
    if (r.n >= 20 && memcmp(p, "XYZ2", 4) == 0) {
        int32_t code = (int32_t)be32(p + 4);
        size_t off = 8, len[3]; const unsigned char *seg[3];
        for (int i = 0; i < 3; i++) {
            if (off + 4 > r.n) goto bad;
            len[i] = be32(p + off); off += 4;
            if (off + len[i] > r.n) goto bad;
            seg[i] = p + off; off += len[i];
        }
        if (off != r.n) goto bad;
        fwrite(seg[0], 1, len[0], stdout);
        fwrite(seg[2], 1, len[2], stdout);
        fflush(stdout);
        fwrite(seg[1], 1, len[1], stderr);
        return code;
    }
    // JSON：98 = 版本不一致，自己执行（批处理的标准输入已经读掉了，转给主程序）
    if (mismatch_reply(r.p, r.n)) {
        if (isolate) return read_isolation_unavailable();
        if (d && strcmp(d, "1") == 0) {
            fprintf(stderr, "error: DAEMON_VERSION_MISMATCH. A matching daemon is required. No local fallback.\n");
            return 5;
        }
        if (in.p) {
            int pfd[2];
            if (pipe(pfd) == 0) {
                if (fork() == 0) { close(pfd[0]); write_all(pfd[1], in.p, in.n); _exit(0); }
                close(pfd[1]); dup2(pfd[0], 0); close(pfd[0]);
            }
        }
        exec_core();
    }
bad:
uncertain:
    fprintf(stderr, "error: TRANSPORT_OUTCOME_UNCERTAIN; daemon may have executed the command. Inspect target before retrying; no local fallback.\n");
    return 75;
}
