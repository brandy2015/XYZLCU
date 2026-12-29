// A short-lived substitute for the one disposable planner. It knows nothing
// about the network, credentials, targets or user files. It always self-exits.
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static volatile sig_atomic_t received;
static void record_stop(int number) { received = number; }

static int mark(const char *file, const char *value) {
    int fd = open(file, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
    if (fd < 0) return 0;
    size_t length = strlen(value);
    int ok = write(fd, value, length) == (ssize_t)length;
    return close(fd) == 0 && ok;
}

static int emit_reply(const char *text) {
    puts("{\"type\":\"thread.started\",\"thread_id\":\"fixture\"}");
    puts("{\"type\":\"turn.started\"}");
    printf("{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\","
           "\"id\":\"local\",\"text\":\"%s\"}}\n", text);
    puts("{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":0,\"cached_input_tokens\":0,"
         "\"cache_write_input_tokens\":0,\"output_tokens\":0,\"reasoning_output_tokens\":0}}");
    return fflush(stdout) ? 8 : 0;
}

// Repeat the four known Practice actions. Never interpret any prompt,
// disclose its contents or allow a second plan in this fixture mode.
static int position_reply(void) {
    if (!mark("../../position-plan", "1")) {
        (void)mark("../../position-extra", "1");
        return 7;
    }
    usleep(950000);
    return emit_reply("{\\\"outcome\\\":\\\"plan\\\",\\\"steps\\\":[{\\\"kind\\\":\\\"press\\\",\\\"target\\\":\\\"B\\\"},{\\\"kind\\\":\\\"press\\\",\\\"target\\\":\\\"A\\\"},{\\\"kind\\\":\\\"press\\\",\\\"target\\\":\\\"A\\\"},{\\\"kind\\\":\\\"press\\\",\\\"target\\\":\\\"A\\\"}]}");
}

// The full-text probe follows the same process, framing and menu path as
// the signed-in check. Publish a plan and one item only, with no source data
// in the marker files. Any further invocation invalidates the test.
static int full_phrase_reply(void) {
    int plan = mark("../../full-plan", "1");
    if (!plan && (errno != EEXIST || !mark("../../full-item", "1"))) {
        (void)mark("../../full-extra", "1");
        return 7;
    }
    // The UI observes planning, then requests a pause during the first item.
    usleep(650000);
    const char *text = plan
        ? "{\\\"supported\\\":true,\\\"title\\\":\\\"待办\\\",\\\"sections\\\":[\\\"青松\\\",\\\"红枫\\\"]}"
        : "{\\\"supported\\\":true,\\\"document\\\":\\\"青松组周三整理设计反馈。\\\"}";
    return emit_reply(text);
}

int main(int argc, char **argv) {
    if (argc == 3 && strcmp(argv[1], "guide-mode") == 0) {
        usleep(850000);
        return 6;
    }
    if (argc == 3 && strcmp(argv[1], "serve") == 0 && strcmp(argv[2], "--status") == 0) {
        puts("{\"running\":false}");
        return 0;
    }
    if (argc == 2 && strcmp(argv[1], "--fixture-timeout") == 0) {
        signal(SIGTERM, SIG_IGN);
        usleep(900000);
        return 0;
    }
    if (argc == 2 && strcmp(argv[1], "--fixture-oversize") == 0) {
        for (int i = 0; i < 1200000; i++) putchar('x');
        return 0;
    }
    if (argc < 2 || strcmp(argv[1], "--no-daemon") != 0) return 2;
    // Runner's current directory is the private xyzlcu-task-UUID/work.
    FILE *mode_file = fopen("../../quit-fixture-mode", "r");
    char mode[32] = {0};
    if (!mode_file || !fgets(mode, sizeof(mode), mode_file) || fclose(mode_file)) return 3;
    int resistant = !strcmp(mode, "resistant");
    int laggard = !strcmp(mode, "laggard");
    if (signal(SIGINT, (resistant || laggard) ? SIG_IGN : record_stop) == SIG_ERR ||
        signal(SIGTERM, laggard ? SIG_IGN : record_stop) == SIG_ERR) return 4;
    // Consume no prompt data outside this process. The adapter closes stdin.
    char buffer[256];
    while (read(STDIN_FILENO, buffer, sizeof(buffer)) > 0) {}
    if (!strcmp(mode, "full-phrase")) return full_phrase_reply();
    if (!strcmp(mode, "panel-position")) return position_reply();
    if (!mark("../../started", "ready")) return 5;
    for (int i = 0; i < 350 && !received; ++i) usleep(10000);
    // Make the child finish measurably later than the first stop request.
    usleep(150000);
    const char *value = received == SIGINT ? "interrupt" : received == SIGTERM ? "terminate" : "own-limit";
    return mark("../../finished", value) ? 0 : 6;
}
