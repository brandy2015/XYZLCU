// XYZLCU (XYZ Local Computer Use) — dependency-free macOS GUI control CLI
// 零依赖的 macOS 图形界面控制命令行工具
// MIT License, Copyright (c) 2026 XYZTech
import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif
import AppKit
import ApplicationServices
import CoreGraphics
import ImageIO
import ScreenCaptureKit
import CoreMedia
import VideoToolbox
import Carbon.HIToolbox
import zlib
import Accelerate
import CryptoKit

// MARK: - 工具函数
/// 守护进程模式下输出写进缓冲区再回传给客户端；普通模式直接打印
var outBuf: String? = nil
func emit(_ s: String) { if outBuf != nil { outBuf! += s; outBuf! += "\n" } else { print(s) } }
func out(_ obj: Any) {
    var payload = obj
    if var dict = obj as? [String: Any] {
        dict = contentionEvidence(dict)
        if inputFrontmostBefore != nil { inputResultEmitted = true }
        payload = dict
    }
    if let d = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
       let s = String(data: d, encoding: .utf8) { emit(s) } else { emit("\(obj)") }
}
struct XErr: Error { let msg: String; let code: Int32; var hint: String? = nil; var policyCode: String? = nil }
/// 出错时抛出，由最外层决定退出码（守护进程里不能直接 exit）
func fail(_ msg: String, code: Int32 = 1) throws -> Never { throw XErr(msg: msg, code: code) }
func dbl(_ s: String) throws -> Double { guard let v = Double(s), v.isFinite else { try fail("不是有限数字: \(s)") }; return v }

var args = Array(CommandLine.arguments.dropFirst())
/// Only parse options before --; text after the delimiter is always literal.
func argumentOptionIndex(_ name: String) -> Int? {
    let end = args.firstIndex(of: "--") ?? args.endIndex
    return args[..<end].firstIndex(of: name)
}
func flag(_ name: String) -> Bool {
    if let i = argumentOptionIndex(name) { args.remove(at: i); return true }; return false
}
func option(_ name: String) -> String? {
    let end = args.firstIndex(of: "--") ?? args.endIndex
    if let i = argumentOptionIndex(name), i + 1 < end { let v = args[i+1]; args.removeSubrange(i...i+1); return v }
    return nil
}
/// Validate before consuming any options: an absent/empty value must never eat the next flag.
func validateOptionValues(_ argv: [String]) throws {
    let valued: Set<String> = Set(["--app", "--at", "--delay", "--depth", "--display", "--duration", "--expect-front", "--focus", "--format", "--h", "--hold", "--id", "--index", "--item", "--label", "--limit", "--max", "--max-nodes", "--max-side", "--nth", "--path", "--permission", "--pid", "--popup", "--quality", "--ref", "--region", "--role", "--scale", "--since", "--wait-change-ms", "--speed", "--subrole", "--timeout", "--title", "--via", "--w", "--window", "--window-id", "--window-title", "--worker-window-id", "--location", "--filename", "--select-path", "--row-select-path", "--open-path", "--expand-path", "--confirm-path", "--ax-timeout-ms", "--range-id", "--expected-value", "--set-value", "--web-group", "--before-title", "--after-title", "--table-id", "--row-offset", "--row-limit", "--select-index", "--expected-cell", "--scroll-fraction", "--out", "-o", "--action", "--hint", "--hold-ms", "--text", "--lane", "--points", "--steps", "--duration-ms", "--json", "--timeout-ms", "--poll-ms", "--regex", "--expect-match"]).union(CLIOptionValuePolicy.breakthroughValuedOptions)
    let end = argv.firstIndex(of: "--") ?? argv.endIndex
    var i = 1
    while i < end {
        if argv[i] == "--text", commandVerb(argv) == "ax" { i += 1; continue }
        if valued.contains(argv[i]) {
            guard i + 1 < end, !argv[i + 1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  CLIOptionValuePolicy.accepts(option: argv[i], value: argv[i + 1]) else {
                throw XErr(msg: "argument error: \(argv[i]) requires a non-empty value", code: 1, policyCode: "ARGUMENT_ERROR")
            }
            i += 2
        } else { i += 1 }
    }
}
/// 路径类选项（--out 等）：值不能以 - 开头（多半是漏了值，把下一个选项吃进来了）
func pathOption(_ names: String...) throws -> String? {
    for n in names {
        guard let i = argumentOptionIndex(n) else { continue }
        guard i + 1 < args.count else { try fail("\(n) 后面缺少路径") }
        let v = args[i + 1]
        if v.hasPrefix("-") { try fail("\(n) 的值「\(v)」以 - 开头，像是漏写了路径；确实要这个文件名请写成 ./\(v)") }
        args.removeSubrange(i...i+1); return v
    }
    return nil
}
/// 选项都取完以后还剩下的 --xxx 多半是拼错的选项：报错，不要当成位置参数（比如当成文件名或要输入的文字）
func rejectUnknownOptions(_ cmd: String) throws {
    let end = args.firstIndex(of: "--") ?? args.endIndex
    if let bad = args[..<end].first(where: { a in a.count > 1 && a.hasPrefix("-") && Double(a) == nil && a.contains(where: { ch in ch.isLetter }) }) {
        try fail("\(cmd): 未知选项 \(bad)（xyzlcu help 查看用法；要输入以 - 开头的文字，在前面加 --）")
    }
    if end < args.endIndex { args.remove(at: end) }
}

func need(_ n: Int, _ usage: String) throws { if args.count < n { try fail("用法: xyzlcu \(usage)") } }
func sleepMs(_ ms: Int) { if ms > 0 { usleep(useconds_t(ms * 1000)) } }
/// 事件之间的间隔（毫秒），可用 --delay N 或环境变量 XYZLCU_DELAY 调整
/// 事件间隔：未显式指定时取当前速度档位的默认值（normal 为 2）。每条命令重新计算，守护进程不会残留上一次的值。
var stepDelay: Int = 2
var inheritedStepDelay: Int? = nil   // 守护进程收到的客户端 XYZLCU_DELAY（req["delay"]）
var batchStepDelay: Int? = nil       // batch/run 外层的 --delay
var batchSpeedProfile: SpeedProfile? = nil  // batch/run 外层的 --speed 档位
/// 每条命令重新读取配置，守护进程里不会把上一次的 --hold / --speed 留给下一次。
var clickHoldMs = 60, keyHoldMs = 30
var hoverDelayMs = 75
var doubleClickGapMs = 40
var activeSpeedProfile: SpeedProfile = .normal

/// 当前命令之前的第一个位置参数（跳过前面的选项及其值），用于判断 replay。
func speedCommandVerb(_ argv: [String]) -> String? {
    let valued: Set<String> = ["--app", "--at", "--delay", "--hold", "--pid", "--speed", "--via", "--expect-front", "--timeout", "--window", "--window-title", "--out", "-o"]
    let end = argv.firstIndex(of: "--") ?? argv.count
    var i = 0
    while i < end {
        let a = argv[i]
        if a.count > 1 && a.hasPrefix("-") && Double(a) == nil {
            i += valued.contains(a) ? 2 : 1
        } else { return a }
    }
    return nil
}

/// 取出 --speed normal|fast|turbo|instant|hyper；replay 的数字 --speed N 留给 replay 自己解析。
func takeSpeedProfileOption(_ argv: [String]) throws -> SpeedProfile? {
    guard let i = argumentOptionIndex("--speed"), i + 1 < args.count else { return nil }
    let raw = args[i + 1]
    switch SpeedProfile.disposition(of: raw, commandIsReplay: speedCommandVerb(argv) == "replay") {
    case .profile(let p): args.removeSubrange(i...i+1); return p
    case .replayMultiplier: return nil
    case .invalid: try fail(SpeedProfile.invalidMessage(raw))
    }
}

func validatedStepDelay(_ raw: String) throws -> Int {
    guard let value = Double(raw), value.isFinite, (0...Double(SocketExchangeBudget.defaultTimeoutMs)).contains(value) else {
        try failPolicy("--delay requires finite milliseconds from 0 to \(SocketExchangeBudget.defaultTimeoutMs)",
                       code: 1, policy: "ARGUMENT_ERROR")
    }
    return Int(value)
}

func configureTiming(_ argv: [String]) throws {
    let cliProfile = try takeSpeedProfileOption(argv)
    // The control-center speed switch is only consulted when nothing above selected a profile.
    let uiProfile = (cliProfile == nil && batchSpeedProfile == nil) ? agentControlUISpeed() : nil
    guard let profile = SpeedProfile.resolve(cli: cliProfile, inherited: batchSpeedProfile, env: envv("XYZLCU_SPEED"), ui: uiProfile) else {
        try fail("XYZLCU_SPEED=\(envv("XYZLCU_SPEED") ?? ""): 速度档位只能是 \(SpeedProfile.names)")
    }
    activeSpeedProfile = profile
    let holdRaw = option("--hold")
    var explicitHold: Int? = nil
    if let raw = holdRaw {
        guard let n = Int(raw), (0...60_000).contains(n) else { try fail("--hold requires milliseconds from 0 to 60000") }
        explicitHold = n
    }
    let envHold = Int(envv("XYZLCU_CLICK_HOLD") ?? "")
    var explicitDelay: Int? = nil
    if let d = option("--delay") { explicitDelay = try validatedStepDelay(d) }
    else if let d = batchStepDelay ?? inheritedStepDelay { explicitDelay = try validatedStepDelay(String(d)) }
    else if let d = envv("XYZLCU_DELAY"), !d.isEmpty { explicitDelay = try validatedStepDelay(d) }
    let t = SpeedProfile.timing(profile: profile, explicitDelay: explicitDelay, explicitEnvHold: envHold, explicitHold: explicitHold)
    stepDelay = t.stepDelayMs; clickHoldMs = t.clickHoldMs; keyHoldMs = t.keyHoldMs
    hoverDelayMs = t.hoverDelayMs; doubleClickGapMs = t.doubleClickGapMs
}
let eventSource = localInputSource(.hidSystemState)

// MARK: - 权限
func axTrusted() -> Bool { AXIsProcessTrusted() }
/// All capture admission is based on a fresh public Core Graphics preflight.
private var capturePermissionEpoch = CapturePermissionEpoch()
// Serialized on the same command thread as the permission epoch. A prior
// denial is diagnostic only and never authorizes a subsequent capture.
private var lastSCKDenied = false
func observeScreenCapturePermission() -> UUID? {
    let observation = capturePermissionEpoch.observe(granted: CGPreflightScreenCaptureAccess())
    if observation == nil { invalidateScreenCaptureState() }
    return observation
}
func screenTrusted() -> Bool { observeScreenCapturePermission() != nil }
func screenCapturePermissionFailure() -> XErr {
    let info = responsibleProcessInfo()
    let host = info["name"] as? String ?? "当前宿主"
    let hint = MacPermission.screenRecording.settingsGuidance(host: host)
    return XErr(msg: "屏幕录制权限不可用或在本次截图期间发生变化，已拒绝继续。\(hint)", code: 2,
                hint: hint, policyCode: "TCC_SCREEN_RECORDING_REQUIRED")
}
func screenLocked() -> Bool {
    guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
    return (d["CGSSessionScreenIsLocked"] as? Bool) ?? ((d["CGSSessionScreenIsLocked"] as? Int) == 1)
}
/// 锁屏时键鼠事件会落到登录窗口（密码框），默认拒绝执行；没有辅助功能权限时事件会被系统静默丢弃，直接报错
func guardUnlocked() throws {
    try requirePermission(.accessibility)
    if screenLocked() && !flag("--force") { try fail("屏幕已锁定，键鼠操作会进入锁屏密码框，已拒绝。解锁后再试（或加 --force）", code: 3) }
}

typealias RespFn = @convention(c) (pid_t) -> pid_t
func responsiblePid(_ pid: pid_t) -> pid_t? {
    guard let h = dlopen(nil, RTLD_NOW), let sym = dlsym(h, "responsibility_get_pid_responsible_for_pid") else { return nil }
    let f = unsafeBitCast(sym, to: RespFn.self)
    let r = f(pid); return r > 0 ? r : nil
}
/// Absolute, symlink-resolved path of this running executable that still exists
/// on disk. proc_pidpath(getpid()) returns 0 once the installer's directory
/// swap (renamex_np RENAME_SWAP) moves the running daemon's binary into a
/// staging directory that is then deleted, so a daemon started before an
/// upgrade reports "?". _NSGetExecutablePath keeps the launch path, which the
/// installer keeps stable (~/.local/bin/.xyzlcu-install/active/xyzlcu-core),
/// so it still resolves to the currently installed binary.
func selfExecutablePath() -> String {
    let fm = FileManager.default
    func verified(_ raw: String?) -> String? {
        guard var p = raw, !p.isEmpty, p != "?" else { return nil }
        if !p.hasPrefix("/") {
            if p.contains("/") { p = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(p).path }
            else if let found = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
                .map({ URL(fileURLWithPath: String($0)).appendingPathComponent(p).path })
                .first(where: { fm.isExecutableFile(atPath: $0) }) { p = found }
            else { return nil }
        }
        if let r = realpath(p, nil) { p = String(cString: r); free(r) }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: p, isDirectory: &isDir), !isDir.boolValue, fm.isExecutableFile(atPath: p) else { return nil }
        return p
    }
    var size: UInt32 = 0
    _ = _NSGetExecutablePath(nil, &size)
    if size > 0 {
        var buf = [CChar](repeating: 0, count: Int(size) + 1)
        if _NSGetExecutablePath(&buf, &size) == 0, let p = verified(String(cString: buf)) { return p }
    }
    if let p = verified(pathOf(getpid())) { return p }
    if let p = verified(Bundle.main.executablePath) { return p }
    if let p = verified(CommandLine.arguments.first) { return p }
    return "?"
}

func pathOf(_ pid: pid_t) -> String {
    var buf = [CChar](repeating: 0, count: 4096)
    let n = proc_pidpath(pid, &buf, UInt32(buf.count))
    return n > 0 ? String(cString: buf) : "?"
}

/// TCC 以负责进程（终端 / MCP 宿主）归属权限，而不一定以 xyzlcu 二进制归属。
func responsibleProcessInfo() -> [String: Any] {
    let pid = responsiblePid(getpid()) ?? getpid(), path = pathOf(pid)
    let app = NSRunningApplication(processIdentifier: pid)
    var bundle = app?.bundleURL.flatMap { Bundle(url: $0) }
    if bundle == nil, let r = path.range(of: ".app/") { bundle = Bundle(path: String(path[..<r.lowerBound]) + ".app") }
    let name = app?.localizedName ?? (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? URL(fileURLWithPath: path).lastPathComponent
    return ["pid": Int(pid), "name": name, "path": path, "bundleId": app?.bundleIdentifier ?? bundle?.bundleIdentifier ?? ""]
}
// MARK: - 鼠标
func mainDisplayHeight() -> CGFloat { CGDisplayBounds(CGMainDisplayID()).height }
/// 键盘事件的目标：nil = 系统 HID 事件流（发给前台应用）；设了 pid 就直接投递给该进程（--app）
var globalEventsCreated = 0, globalEventsPosted = 0
var keyTargetPid: pid_t? = nil
/// A held button can belong to a window drag that began before this command.
/// Only a shared HID sequence can own a button. Never filter the user's events.
func guardPointerFree(excluding owned: Set<UInt32> = [], buttonDown: (CGEventSourceStateID, CGMouseButton) -> Bool = {
    CGEventSource.buttonState($0, button: $1)
}) throws {
    for button: CGMouseButton in [.left, .right, .center] where !owned.contains(button.rawValue) {
        if buttonDown(.hidSystemState, button) || buttonDown(.combinedSessionState, button) {
            try failPolicy("A mouse button is in use. Further input refused. Inspect any earlier effects.",
                           policy: "POINTER_IN_USE")
        }
    }
}
func post(_ e: CGEvent?, checkDeadline: Bool = true, ownedButtons: Set<UInt32> = []) throws {
    guard let e, eventSource != nil else {
        try failPolicy("Could not create input event.", code: 4, policy: "MOUSE_EVENT_CREATION_FAILED")
    }
    try guardOngoingAgentMutation()
    try guardGuideSession("click")
    try guardUnlocked()
    let keyboard = e.type == .keyDown || e.type == .keyUp || e.type == .flagsChanged
    try guardGlobalInput(checkDeadline: checkDeadline, pointer: keyboard ? nil : e.location)
    try guardPointerFree(excluding: ownedButtons)
    if checkDeadline { try checkCommandDeadline() }
    globalEventsPosted += 1
    lastInputAt = Date()
    e.post(tap: .cghidEventTap)
}
func postKey(_ e: CGEvent?, checkDeadline: Bool = true, recipient: KeyboardRecipient? = nil) throws {
    guard let e else { try failPolicy("Could not create keyboard event.", code: 4, policy: "KEY_EVENT_CREATION_FAILED") }
    let destination = try recipient ?? KeyboardRecipient()
    try destination.verify(checkDeadline: checkDeadline)
    lastInputAt = Date()
    if let pid = destination.pid {
        stampPIDTarget(e, pid: pid, windowId: destination.background?.windowId)
        e.postToPid(pid)
    } else {
        globalEventsPosted += 1
        e.post(tap: .cghidEventTap)
    }
}
func mouse(_ type: CGEventType, _ p: CGPoint, _ btn: CGMouseButton = .left, clicks: Int64 = 1,
           ownedButtons: Set<UInt32> = []) throws {
    let release = [.leftMouseUp, .rightMouseUp, .otherMouseUp].contains(type)
    try guardUserTakeover(mutating: true)
    try guardGlobalInput(checkDeadline: !release)
    let start = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type)
    globalEventsCreated += 1
    guard let e = CGEvent(mouseEventSource: eventSource, mouseType: type, mouseCursorPosition: p, mouseButton: btn)
    else { try failPolicy("Could not create mouse event.", code: 4, policy: "MOUSE_EVENT_CREATION_FAILED") }
    e.setIntegerValueField(.mouseEventClickState, value: clicks)
    try post(e, checkDeadline: !release, ownedButtons: start ? [] : ownedButtons.union([btn.rawValue]))
    noteAgentPointer(p)
}
func click(_ p: CGPoint, right: Bool, double: Bool,
           clone: CursorHighlightPolicy.CloneIdentity = .default) throws {
    _ = try pointerPosition(x: p.x, y: p.y)
    let highlightFrom = cursorPos()
    let (down, up, btn): (CGEventType, CGEventType, CGMouseButton) = right ? (.rightMouseDown, .rightMouseUp, .right) : (.leftMouseDown, .leftMouseUp, .left)
    try mouse(.mouseMoved, p)
    try waitForPointer(max(stepDelay, hoverDelayMs))
    for count: Int64 in 1...(double ? 2 : 1) {
        if count == 2 { try waitForPointer(max(stepDelay, doubleClickGapMs)) }
        try holdPointer(wait: { try waitForPointer($0, ownedButtons: [btn.rawValue]) },
                        press: { try mouse(down, p, btn, clicks: count) },
                        release: { try mouse(up, p, btn, clicks: count) })
    }
    showCursorHighlight(.click, from: highlightFrom, to: p, ripple: true,
                        button: CursorHighlightPolicy.button(right: right),
                        clicks: CursorHighlightPolicy.clickCount(double: double),
                        clone: clone)
}
/// Display-only: mint scroll-wheel highlight at the scroll target. Advisory and
/// non-blocking (writes the state file and returns); zero deltas show nothing.
func showScrollHighlight(at p: CGPoint, dx: Double, dy: Double,
                         clone: CursorHighlightPolicy.CloneIdentity = .default) {
    let direction = CursorHighlightPolicy.scrollDirection(dx: dx, dy: dy)
    guard direction != .none else { return }
    showCursorHighlight(.scroll, from: p, to: p, ripple: false, scroll: direction, clone: clone)
}
/// Center of an AX element's global frame (Quartz coordinates), if readable.
func axFrameCenter(_ el: AXUIElement?) -> CGPoint? {
    guard let el = el, let f = frame(el), let x = f["x"], let y = f["y"], let w = f["w"], let h = f["h"] else { return nil }
    return CGPoint(x: CGFloat(x) + CGFloat(w) / 2, y: CGFloat(y) + CGFloat(h) / 2)
}

// MARK: - 键盘
let keyMap: [String: CGKeyCode] = [
    "a":0,"s":1,"d":2,"f":3,"h":4,"g":5,"z":6,"x":7,"c":8,"v":9,"b":11,"q":12,"w":13,"e":14,"r":15,"y":16,"t":17,
    "1":18,"2":19,"3":20,"4":21,"6":22,"5":23,"=":24,"9":25,"7":26,"-":27,"8":28,"0":29,"]":30,"o":31,"u":32,"[":33,
    "i":34,"p":35,"l":37,"j":38,"'":39,"k":40,";":41,"\\":42,",":43,"/":44,"n":45,"m":46,".":47,"`":50,
    "return":36,"enter":36,"tab":48,"space":49,"delete":51,"backspace":51,"esc":53,"escape":53,"forwarddelete":117,
    "home":115,"end":119,"pageup":116,"pagedown":121,"left":123,"right":124,"down":125,"up":126,
    "f1":122,"f2":120,"f3":99,"f4":118,"f5":96,"f6":97,"f7":98,"f8":100,"f9":101,"f10":109,"f11":103,"f12":111,
    "capslock":57,"kpenter":76,
]
let modMap: [String: CGEventFlags] = [
    "cmd":.maskCommand,"command":.maskCommand,"shift":.maskShift,"opt":.maskAlternate,"option":.maskAlternate,"alt":.maskAlternate,
    "ctrl":.maskControl,"control":.maskControl,"fn":.maskSecondaryFn,
]
/// 解析 cmd+shift+s 这样的组合键，返回（键码、修饰键、主键名）
func parseCombo(_ combo: String) throws -> (CGKeyCode, CGEventFlags, String) {
    // 单独的 "+" 键写成 cmd++ 时最后一段为空，这里不支持，用 shift+= 代替
    let parts = combo.lowercased().split(separator: "+").map(String.init)
    var flags: CGEventFlags = []
    var key: CGKeyCode? = nil, name = ""
    for p in parts {
        if let m = modMap[p] { flags.insert(m) }
        else if let k = keyMap[p] { key = k; name = p }
        else { try fail("未知按键: \(p)") }
    }
    guard let k = key else { try fail("组合键里没有主键: \(combo)") }
    return (k, flags, name)
}
func postCombo(_ k: CGKeyCode, _ flags: CGEventFlags) throws {
    try KeyboardRecipient().pair(k, flags: flags)
}
func pressCombo(_ combo: String) throws { let (k, f, _) = try parseCombo(combo); try postCombo(k, f) }
func typeText(_ text: String) throws {
    try KeyboardRecipient().type(text)
}

// MARK: - 应用 / 窗口
/// NSWorkspace.runningApplications 每次（runloop 转过之后）都返回新的 NSRunningApplication 对象，
/// 对每个对象读第一个属性（连 processIdentifier 都算）都要向 LaunchServices 发一次同步 XPC：140 个进程约 8–15 毫秒。
/// 所以守护进程自己维护一张应用表：最多 10 秒整体刷新一次，中间靠启动 / 退出 / 激活 / 隐藏通知更新。
/// 表里找不到时（比如刚启动的后台进程）再整体扫一遍。
struct AppMeta { let name: String?; let bid: String?; let lname: String; let lbid: String; let file: String }
struct AppEntry { let app: NSRunningApplication; let pid: pid_t; let meta: AppMeta; var regular: Bool; var hidden: Bool; let order: Int }
var appTable: [pid_t: AppEntry] = [:], appTableAt = Date.distantPast, appOrder = 0
var appObservers: [NSObjectProtocol] = []
func makeMeta(_ a: NSRunningApplication) -> AppMeta {
    let n = a.localizedName, b = a.bundleIdentifier
    return AppMeta(name: n, bid: b, lname: n?.lowercased() ?? "", lbid: b?.lowercased() ?? "",
                   file: a.bundleURL?.deletingPathExtension().lastPathComponent.lowercased() ?? "")
}
func makeEntry(_ a: NSRunningApplication) -> AppEntry {
    let r = a.activationPolicy == .regular
    appOrder += 1
    return AppEntry(app: a, pid: a.processIdentifier, meta: makeMeta(a), regular: r, hidden: r && a.isHidden, order: appOrder)
}
/// 当前所有进程（守护进程里走缓存表；force 时整体刷新）
func appEntries(force: Bool = false) -> [AppEntry] {
    if !daemonMode { appOrder = 0; return NSWorkspace.shared.runningApplications.map(makeEntry) }
    if force || Date().timeIntervalSince(appTableAt) > 10 {
        appOrder = 0; var t: [pid_t: AppEntry] = [:]
        for a in NSWorkspace.shared.runningApplications { let e = makeEntry(a); if e.pid > 0 { t[e.pid] = e } }
        appTable = t; appTableAt = Date()
    }
    return appTable.values.sorted { $0.order < $1.order }
}
func appMeta(_ a: NSRunningApplication) -> AppMeta {
    if daemonMode, let e = appTable[a.processIdentifier] { return e.meta }
    return makeMeta(a)
}
extension NSRunningApplication {
    var xName: String? { appMeta(self).name }
    var xBundleId: String? { appMeta(self).bid }
}
/// 守护进程启动时调用：用 NSWorkspace 通知维护应用表
func watchApps() {
    let nc = NSWorkspace.shared.notificationCenter
    func app(_ n: Notification) -> NSRunningApplication? { n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication }
    func upsert(_ n: Notification) { if let a = app(n) { let e = makeEntry(a); if e.pid > 0 { appTable[e.pid] = e } } }
    appObservers.append(nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: nil) { n in
        if let a = app(n) { appTable[a.processIdentifier] = nil } })
    // 启动、激活（菜单栏应用打开窗口变成普通应用通常伴随激活）：重新读这一个应用
    appObservers.append(nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: nil, using: upsert))
    appObservers.append(nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil, using: upsert))
    appObservers.append(nc.addObserver(forName: NSWorkspace.didHideApplicationNotification, object: nil, queue: nil) { n in
        if let a = app(n) { appTable[a.processIdentifier]?.hidden = true } })
    appObservers.append(nc.addObserver(forName: NSWorkspace.didUnhideApplicationNotification, object: nil, queue: nil) { n in
        if let a = app(n) { appTable[a.processIdentifier]?.hidden = false } })
}
func findAppOnce(_ name: String, force: Bool = false) -> NSRunningApplication? {
    let l = name.lowercased()
    let es = appEntries(force: force)
    let exact = es.filter { $0.meta.lname == l || $0.meta.lbid == l || $0.meta.file == l }
    let candidates = exact.isEmpty ? es.filter { $0.regular && $0.meta.lname.contains(l) } : exact
    if candidates.count <= 1 { return candidates.first?.app }
    let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
    let ownerRanks = captureOwnerRanks(windows)
    return candidates.sorted {
        let a = ownerRanks[Int($0.pid)] != nil, b = ownerRanks[Int($1.pid)] != nil
        if a != b { return a }
        if $0.regular != $1.regular { return $0.regular }
        let ar = ownerRanks[Int($0.pid)] ?? Int.max, br = ownerRanks[Int($1.pid)] ?? Int.max
        if ar != br { return ar < br }
        return $0.order < $1.order
    }.first?.app
}
func appInfo(_ e: AppEntry, front: pid_t) -> [String: Any] {
    ["name": e.meta.name ?? "", "bundleId": e.meta.bid ?? "", "pid": Int(e.pid), "active": e.pid == front, "hidden": e.hidden]
}

// MARK: - 辅助功能树
func attr(_ el: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?; return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
}
func str(_ el: AXUIElement, _ name: String) -> String? {
    guard let v = attr(el, name) else { return nil }
    if let s = v as? String { return s.isEmpty ? nil : s }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}
private func axValues(_ element: AXUIElement, _ names: CFArray) -> [AnyObject]? {
    var raw: CFArray?
    guard AXUIElementCopyMultipleAttributeValues(element, names, AXCopyMultipleAttributeOptions(rawValue: 0), &raw) == .success,
          let values = raw as? [AnyObject], values.count == CFArrayGetCount(names) else { return nil }
    return values
}

/// One bounded metadata IPC per visited node. A partial AX reply must not
/// be interpreted as "gone" or used to select a supposedly unique match.
func checkedAXValues(_ element: AXUIElement, names: CFArray) throws -> [AnyObject] {
    try checkCommandDeadline()
    guard let values = axValues(element, names), legacyAXReadComplete(values) else {
        try failPolicy("Target metadata is incomplete. Inspect the window before continuing.",
                       code: 5, policy: "AX_OBSERVATION_INCOMPLETE")
    }
    return values
}
private func axFrame(_ position: AnyObject?, _ size: AnyObject?) -> [String: Int]? {
    guard let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
          AXValueGetType(position as! AXValue) == .cgPoint, AXValueGetType(size as! AXValue) == .cgSize else { return nil }
    var point = CGPoint.zero, dimensions = CGSize.zero
    guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
          AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
    // Provider geometry is untrusted. Keep arithmetic headroom for centers and areas.
    let values = [point.x, point.y, dimensions.width, dimensions.height]
    guard values.allSatisfy({ $0.isFinite && abs($0) <= CGFloat(Int32.max) }),
          dimensions.width >= 0, dimensions.height >= 0 else { return nil }
    return ["x": Int(point.x), "y": Int(point.y), "w": Int(dimensions.width), "h": Int(dimensions.height)]
}
func frame(_ el: AXUIElement) -> [String: Int]? {
    guard let pv = attr(el, kAXPositionAttribute), let sv = attr(el, kAXSizeAttribute) else { return nil }
    return axFrame(pv, sv)
}
func children(_ el: AXUIElement) -> [AXUIElement] { (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
func label(_ el: AXUIElement) -> String {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, "AXIdentifier", kAXHelpAttribute]
        .compactMap { str(el, $0) }.first ?? ""
}
/// 一次 IPC 取一个节点要显示的全部属性（原来每个属性一次，一个节点 9 次）
private let nodeAttributeNames = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, "AXIdentifier",
                                  kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute]
private let dumpAttrs = nodeAttributeNames as CFArray
private let compactAttrs = (nodeAttributeNames + [kAXEnabledAttribute, kAXFocusedAttribute]) as CFArray
struct AXNode {
    var role: String; var sub: String?; var texts: [String?]; var frame: [String: Int]?; var kids: [AXUIElement]
    var enabled: Bool?, focused: Bool?
}
func axNode(_ el: AXUIElement, includeState: Bool = false) -> AXNode? {
    guard let v = axValues(el, includeState ? compactAttrs : dumpAttrs) else {
        guard includeState, var node = axNode(el) else { return nil }
        node.enabled = attr(el, kAXEnabledAttribute) as? Bool
        node.focused = attr(el, kAXFocusedAttribute) as? Bool
        return node
    }
    return AXNode(role: axs(clean(v[0])) ?? "?", sub: axs(clean(v[1])), texts: [v[2], v[3], v[4], v[5]].map { axs(clean($0)) },
                  frame: axFrame(v[6], v[7]), kids: (clean(v[8]) as? [AXUIElement]) ?? [],
                  enabled: includeState ? v[9] as? Bool : nil, focused: includeState ? v[10] as? Bool : nil)
}
func short(_ s: String, _ n: Int = 80) -> String {
    let t = s.replacingOccurrences(of: "\n", with: " ")
    return t.count > n ? String(t.prefix(n)) + "…" : t
}
func dump(_ roots: [(AXUIElement, Int)]) {
    var budget = ObservationNodeBudget<AXUIElement>(limit: LegacyAXBudget.dumpNodes)
    var stack: [(AXUIElement, Int, Int)] = []
    var partial = false
    for (root, maxDepth) in roots.reversed() {
        if budget.admit(root) == .admitted { stack.append((root, 0, maxDepth)) }
    }
    while let (el, depth, maxDepth) = stack.popLast() {
        let indent = String(repeating: "  ", count: depth)
        guard let n = observationNode(el), n.role != "?" else {
            emit(indent + "?"); partial = true; continue
        }
        var line = indent + n.role
        if let sub = n.sub { line += "(\(sub))" }
        for (k, t) in zip(["title", "desc", "value", "id"], n.texts) {
            if let t { line += " \(k)=\"\(short(t))\"" }
        }
        if let f = n.frame, let x = f["x"], let y = f["y"], let w = f["w"], let h = f["h"] {
            line += " [\(x),\(y) \(w)x\(h)]"
        }
        emit(line)
        let slice = observationChildren(el, remaining: depth < maxDepth ? budget.remaining : 0)
        partial = partial || slice.partial
        var admitted: [AXUIElement] = []
        for child in slice.nodes {
            switch budget.admit(child) {
            case .admitted: admitted.append(child)
            case .duplicate: partial = true
            case .exhausted: partial = true
            }
        }
        for child in admitted.reversed() { stack.append((child, depth + 1, maxDepth)) }
    }
    if partial { emit("# AX dump resourcePartial=true; bounded or unavailable children; not exhaustive") }
}
// MARK: - 精简树：只列可以操作的控件，每个带编号；click-el --ref 编号 直接按（编号在守护进程里保留到下一次 ax --compact）
let interactiveRoles: Set<String> = ["AXButton", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXComboBox", "AXTextField",
    "AXTextArea", "AXSearchField", "AXSecureTextField", "AXSlider", "AXLink", "AXMenuItem", "AXMenuBarItem", "AXTab", "AXDisclosureTriangle",
    "AXIncrementor", "AXStepper", "AXColorWell", "AXSwitch", "AXToggle", "AXDateField", "AXRow"]
var axRefs: [AXUIElement] = []
var axRefsPid: pid_t = 0
var axRefsFocusSession: String?
/// 锁定模式下输出的坐标相对窗口左上角：输出前减掉这个原点
var coordOrigin: CGPoint? = nil
func relPoint(_ x: Int, _ y: Int) -> (Int, Int) {
    guard let o = coordOrigin else { return (x, y) }
    return (x - Int(o.x.rounded()), y - Int(o.y.rounded()))
}
func relFrame(_ f: [String: Int]) -> [String: Int] {
    var g = f; let (x, y) = relPoint(f["x"] ?? 0, f["y"] ?? 0); g["x"] = x; g["y"] = y; return g
}
/// 窗口里的内容区：网页（AXWebArea）优先；没有网页时取占窗口面积 30% 以上的最大滚动区。
/// ax --compact 先列这些，再列工具栏、标签栏，免得 --max 被 Safari 的标签栏用完
// Observation-only bounded child slices. Do not reuse this truncated
// projection for mutation identity or exhaustive uniqueness checks.
private let observationChildLimit = 256
private let observationAttrs = (Array(nodeAttributeNames.prefix(8)) + [kAXEnabledAttribute, kAXFocusedAttribute]) as CFArray
private let controlObservationAttrs = (Array(nodeAttributeNames.prefix(8)).filter { $0 != kAXValueAttribute }
                                       + [kAXEnabledAttribute, kAXFocusedAttribute]) as CFArray
private let layoutAttrs = [kAXRoleAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray

func observationNode(_ el: AXUIElement, includeValue: Bool = true) -> AXNode? {
    let attributes = includeValue ? observationAttrs : controlObservationAttrs
    guard let v = axValues(el, attributes), legacyAXReadComplete(v),
          let role = axs(clean(v[0])) else { return nil }
    let sub = axs(clean(v[1]))
    let secure = role == "AXSecureTextField" || sub == "AXSecureTextField"
    let identifier = includeValue ? 5 : 4
    return AXNode(role: role, sub: sub,
                  texts: [axs(clean(v[2])), axs(clean(v[3])),
                          includeValue && !secure ? axs(clean(v[4])) : nil, axs(clean(v[identifier]))],
                  frame: axFrame(v[identifier + 1], v[identifier + 2]), kids: [],
                  enabled: v[identifier + 3] as? Bool, focused: v[identifier + 4] as? Bool)
}

/// One metadata round trip per node, with per-attribute transport checks.
/// Child arrays are always fetched separately through the bounded reader.
func groundingNode(_ el: AXUIElement) throws -> AXNode {
    try checkCommandDeadline()
    guard let v = axValues(el, observationAttrs), legacyAXReadComplete(Array(v.prefix(9))),
          let role = axs(clean(v[0])) else {
        try failPolicy("Cannot read complete AX metadata.", code: 5, policy: "LOCATE_INCOMPLETE")
    }
    let sub = axs(clean(v[1]))
    let secure = role == "AXSecureTextField" || sub == "AXSecureTextField"
    let value = secure ? nil : clean(v[4]) as? String
    let texts = [axs(clean(v[2])), axs(clean(v[3])), value, axs(clean(v[5]))]
    let enabled = CFGetTypeID(v[8]) == CFBooleanGetTypeID() ? v[8] as? Bool : nil
    return AXNode(role: role, sub: sub, texts: texts, frame: axFrame(v[6], v[7]), kids: [],
                  enabled: enabled, focused: nil)
}

private func observationChildren(_ el: AXUIElement, remaining: Int) -> (nodes: [AXUIElement], partial: Bool) {
    var count: CFIndex = 0
    let status = AXUIElementGetAttributeValueCount(el, kAXChildrenAttribute as CFString, &count)
    if status == .attributeUnsupported || status == .noValue { return ([], false) }
    guard status == .success, count >= 0 else { return ([], true) }
    let take = min(count, max(0, remaining), observationChildLimit)
    guard take > 0 else { return ([], count > 0) }
    var raw: CFArray?
    guard AXUIElementCopyAttributeValues(el, kAXChildrenAttribute as CFString, 0, take, &raw) == .success,
          let nodes = raw as? [AXUIElement], nodes.count == take else { return ([], true) }
    return (nodes, count > take)
}
func webChildren(_ node: AXUIElement, remaining: Int) throws -> [AXUIElement] {
    let slice = observationChildren(node, remaining: remaining)
    guard !slice.partial else {
        try failPolicy("Web child array incomplete or too wide.", code: 5, policy: "WEB_READ_INCOMPLETE")
    }
    return slice.nodes
}
func contentRoots(_ win: AXUIElement, webOnly: Bool = false) -> (roots: [AXUIElement], partial: Bool) {
    var budget = ObservationNodeBudget<AXUIElement>(limit: 2500)
    _ = budget.admit(win)
    var queue: [(AXUIElement, Int)] = [(win, 0)], head = 0
    var partial = false
    var webs: [AXUIElement] = [], scrolls: [(AXUIElement, Double)] = []
    var windowArea = 0.0
    while head < queue.count {
        let (el, d) = queue[head]; head += 1
        guard let layout = axValues(el, layoutAttrs) else { partial = true; continue }
        let role = axs(clean(layout[0]))
        if d == 0 || role == "AXWebArea" || role == "AXScrollArea" {
            let bounds = axFrame(layout[1], layout[2])
            let area = Double(max(0, bounds?["w"] ?? 0)) * Double(max(0, bounds?["h"] ?? 0))
            if d == 0 { windowArea = area }
            if role == "AXWebArea" { if area > 0 { webs.append(el) }; continue }
            if role == "AXScrollArea" && area > 0 { scrolls.append((el, area)) }
        }
        if d < 12 {
            let children = observationChildren(el, remaining: budget.remaining)
            partial = partial || children.partial
            for child in children.nodes {
                switch budget.admit(child) {
                case .admitted: queue.append((child, d + 1))
                case .duplicate: break
                case .exhausted: partial = true
                }
            }
        }
    }
    if !webs.isEmpty || webOnly { return (webs, partial) }
    if let big = scrolls.max(by: { $0.1 < $1.1 }), windowArea > 0, big.1 >= 0.3 * windowArea { return ([big.0], partial) }
    return ([], partial)
}
func compactDump(_ roots: [AXUIElement], maxDepth: Int, maxItems: Int, withText: Bool = false, skip: [AXUIElement] = [], windowID: Int? = nil, strictDepth: Bool = false, controlsOnly: Bool = false) throws -> (lines: [String], visited: Int, partial: Bool, truncated: Bool) {
    var lines: [String] = [], visited = 0
    var partial = false
    var budget = ObservationNodeBudget<AXUIElement>(limit: 5000)
    // 第三项是可见区域（窗口 / 滚动区的交集）：滚出可视范围的控件不列，也不往下走
    var stack: [(AXUIElement, Int, CGRect)] = []
    for root in roots {
        switch budget.admit(root) {
        case .admitted: stack.append((root, 0, .infinite))
        case .duplicate: break
        case .exhausted: partial = true
        }
    }
    stack.reverse()
    let skipCount = skip.count
    while lines.count < maxItems, let (el, d, clip0) = stack.popLast() {
        try checkCommandDeadline()
        visited += 1
        // 已经先列过的内容区，第二遍（整个窗口）时跳过整棵子树
        if skipCount > 0 && d > 0 && skip.contains(where: { CFEqual($0, el) }) { continue }
        guard let n = observationNode(el, includeValue: !controlsOnly) else { partial = true; continue }
        // 隐藏 / 零尺寸的控件不列（看不见也点不到）
        let fr = n.frame.map { CGRect(x: $0["x"]!, y: $0["y"]!, width: $0["w"]!, height: $0["h"]!) }
        var clip = clip0
        if let r = fr, r.width > 0, r.height > 0, ["AXWindow", "AXScrollArea", "AXSheet", "AXDrawer", "AXWebArea"].contains(n.role) { clip = clip.intersection(r) }
        if let r = fr, r.width > 0, r.height > 0, !clip.isInfinite, !clip0.isInfinite, !r.intersects(clip0) { continue }
        let visible = (fr.map { $0.width > 0 && $0.height > 0 } ?? false) && (fr.map { clip0.isInfinite || clip0.contains(CGPoint(x: $0.midX, y: $0.midY)) } ?? false)
        let hasText = n.texts.contains { $0 != nil }
        if visible && interactiveRoles.contains(n.role) && (n.role != "AXRow" || hasText) {
            axRefs.append(el)
            let digest = axRefGeneration == nil ? nil : n.compactLabelDigest
            if axRefGeneration != nil && digest == nil { partial = true }
            rememberCompactSnapshot(role: n.role, title: n.compactTitle,
                                    enabled: n.enabled, focused: n.focused, frame: n.frame, pid: axRefsPid,
                                    windowID: windowID, labelDigest: digest)
            var line = "[\(axRefs.count)] \(n.role.dropFirst(2))"
            if let sub = n.sub, sub != "AXStandardWindow" { line += "(\(ObservationText.subrole(sub)))" }
            let label = n.compactLabel
            if let l = label { line += " " + ObservationText.quoted(l, limit: 60) }
            if let v = n.texts[2], v != label { line += " =" + ObservationText.quoted(v, limit: 40) }
            if let f = n.frame { let (cx, cy) = relPoint(f["x"]! + f["w"]! / 2, f["y"]! + f["h"]! / 2); line += " @\(cx),\(cy)" }
            line += " enabled=\(n.enabled.map(String.init) ?? "unknown")"
            line += " focused=\(n.focused.map(String.init) ?? "unknown")"
            lines.append(line)
        } else if withText && !controlsOnly && visible && n.role == "AXStaticText",
                  let t = ObservationText.label(n.texts[2], n.texts[0], nil) {
            lines.append("  " + ObservationText.quoted(t, limit: 80))
        }
        if d == maxDepth && strictDepth && observationChildren(el, remaining: 0).partial {
            partial = true
        }
        if d < maxDepth && !(n.role == "AXMenuBarItem" || n.role == "AXMenuItem") {
            let children = observationChildren(el, remaining: budget.remaining)
            partial = partial || children.partial
            var admitted: [AXUIElement] = []
            for child in children.nodes {
                switch budget.admit(child) {
                case .admitted: admitted.append(child)
                case .duplicate: break
                case .exhausted: partial = true
                }
            }
            for child in admitted.reversed() { stack.append((child, d + 1, clip)) }
        }
    }
    try checkCommandDeadline()
    return (lines, visited, partial, partial || !stack.isEmpty || lines.count >= maxItems)
}
func axRoot(_ appName: String?) throws -> (AXUIElement, NSRunningApplication) {
    try requirePermission(.accessibility)
    let app: NSRunningApplication
    if let n = commandTargetPid.map({ "pid:\($0)" }) ?? appName { guard let a = findApp(n) else { try fail("找不到应用: \(n)") }; app = a }
    else { guard let a = NSWorkspace.shared.frontmostApplication else { try fail("没有前台应用") }; app = a }
    let ax = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(ax, 3)
    return (ax, app)
}

/// 守护进程里应用列表靠主 runloop 更新；找不到时让 runloop 转一下再找一次
var daemonMode = false
func pumpRunLoop() { if daemonMode { RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02)) } }
/// 只处理已经排队的 runloop 事件，不等待（apps 用；原来固定等 20 毫秒）
func drainRunLoop() {
    guard daemonMode else { return }
    var n = 0
    while n < 64, CFRunLoopRunInMode(.defaultMode, 0, true) == .handledSource { n += 1 }
}
func findApp(_ name: String) -> NSRunningApplication? {
    if name.hasPrefix("pid:"), let p = Int32(name.dropFirst(4)) { return NSRunningApplication(processIdentifier: p) }
    if let a = findAppOnce(name) { return a }
    if daemonMode { pumpRunLoop(); return findAppOnce(name, force: true) }
    return nil
}

// MARK: - Shared targeting and input safety (also exercised by selftest)
var commandTargetPid: pid_t? = nil
var allowGlobalInput = false
var explicitGlobalApp: String? = nil
var verifiedGlobalTarget: pid_t? = nil
var commandHasLock = false
var expectedFrontName: String? = nil
var inputFrontmostBefore: [String: Any]? = nil
var inputResultEmitted = false
var inputPointerBefore: CGPoint? = nil
var assertNoContention = false
var observedContention = false
var contentionAssertFailed = false
var actionProducesVerification = false
func contentionDetected(beforePid: Int, afterPid: Int, before: CGPoint, after: CGPoint) -> Bool {
    beforePid != afterPid || before != after
}
func contentionEvidence(_ object: [String: Any]) -> [String: Any] {
    guard let before = inputFrontmostBefore, let pointer = inputPointerBefore else { return object }
    let after = frontmostInfo(), current = cursorPos()
    let sample = ContentionClassifier.Sample(
        beforePid: before["pid"] as? Int ?? -1, afterPid: after["pid"] as? Int ?? -1,
        beforeX: pointer.x, beforeY: pointer.y, afterX: current.x, afterY: current.y,
        globalEventsPosted: globalEventsPosted, xyzlcuMovedCursor: agentMovedSharedPointer, background: bgMode)
    let detected = ContentionClassifier.observedContention(sample)
    observedContention = observedContention || detected
    contentionAssertFailed = contentionAssertFailed || ContentionClassifier.assertFails(sample)
    var result = object
    result["frontmostBefore"] = before; result["frontmostAfter"] = after
    result["pointerBefore"] = ["x": pointer.x, "y": pointer.y]
    result["pointerAfter"] = ["x": current.x, "y": current.y]
    if agentMovedSharedPointer, let posted = lastAgentPostedPointer {
        // Distinguish our own final dispatch from a later user movement.
        result["lastPostedPointer"] = ["x": posted.x, "y": posted.y]
    }
    result["contention"] = observedContention
    result["contentionKind"] = ContentionClassifier.classify(sample).rawValue
    if bgMode, let target = bgCache {
        if result["windowId"] == nil { result["windowId"] = Int(target.windowId) }
        if result["coords"] == nil { result["coords"] = "window" }
        result["locked"] = target.locked
    }
    if actionProducesVerification && result["route"] != nil && result["verified"] == nil {
        result["verified"] = false; result["reason"] = "Action dispatched; no application state change was verified."
    }
    if actionProducesVerification && result["verified"] as? Bool == false && result["reason"] == nil {
        result["reason"] = "No verified target state change; inspect per-route evidence and read back the target before retrying."
    }
    if assertNoContention && contentionAssertFailed {
        result["ok"] = false; result["error"] = "contention detected"
        result["hint"] = "XYZLCU posted global events, moved the shared pointer, or the frontmost application changed. User pointer drift during a background command is reported as contentionKind=userPointer and does not fail this assertion."
    }
    return result
}
func refuseGlobal(_ hint: String) throws -> Never {
    throw XErr(msg: "refused: would use global input", code: 6, hint: hint)
}
// Menus are app-wide. Restrict strict locks to known document-scoped editing actions.
func guardScopedMenu(_ path: [[String]]) throws {
    guard inputPolicy.strict && !inputPolicy.permitsForeground else { return }
    let levels = path.map { Set($0.map(menuNorm)) }
    guard levels.count == 2, !levels[0].isEmpty, !levels[1].isEmpty,
          levels[0].isSubset(of: ["edit", "编辑"]),
          levels[1].isSubset(of: ["select all", "全选", "undo", "撤销", "redo", "重做"]) else {
        try fail("refused: menu is not confined to the locked window; use --allow-foreground for an intentional app-wide menu action", code: 6)
    }
}
func scopedShortcutMenuAllowed(_ path: String) -> Bool {
    guard inputPolicy.strict && !inputPolicy.permitsForeground else { return true }
    let parts = path.components(separatedBy: ">").map(menuNorm).filter { !$0.isEmpty }
    guard let first = parts.first, let last = parts.last, parts.count >= 2 else { return false }
    if inputPolicy.permitsGlobal && ["copy", "cut", "paste", "拷贝", "复制", "剪切", "粘贴"].contains(last) { return true }
    if ["edit", "编辑"].contains(first) {
        return ["select all", "全选"].contains(last) || ["undo", "redo", "撤销", "重做"].contains { last == $0 || last.hasPrefix($0 + " ") }
    }
    return ["format", "格式", "font", "字体"].contains(first) && ["bold", "italic", "underline", "粗体", "斜体", "下划线"].contains(last)
}
func guardScopedKey(key: String, flags: CGEventFlags) throws {
    guard inputPolicy.strict else { return }
    if flags.contains(.maskCommand) && ["c", "x", "v"].contains(key) {
        if !inputPolicy.permitsGlobal { try refuseGlobal("Clipboard shortcuts affect the system pasteboard. Use AX text routes, or explicitly --allow-global.") }
        return
    }
    if inputPolicy.permitsForeground { return }
    let navigation: Set<String> = ["left", "right", "up", "down", "home", "end", "pageup", "pagedown", "delete", "backspace", "forwarddelete"]
    if flags.contains(.maskControl) || flags.contains(.maskSecondaryFn) ||
        (flags.contains(.maskCommand) && !Set(["a", "z", "b", "i", "u"]).union(navigation).contains(key)) {
        try fail("refused: shortcut may escape the locked window; use --allow-foreground for an intentional app-wide shortcut", code: 6)
    }
}

func frontmostInfo() -> [String: Any] {
    drainRunLoop()
    guard let a = NSWorkspace.shared.frontmostApplication else { return ["pid": -1, "name": "", "bundleId": ""] }
    return ["pid": Int(a.processIdentifier), "name": a.xName ?? "", "bundleId": a.bundleIdentifier ?? ""]
}
/// Pure policy: permission to use HID never overrides an explicit foreground target.
func globalInputRefusal(background: Bool, allow: Bool, target: pid_t?, front: pid_t, expected: pid_t?) -> String? {
    if !background && !allow && target == nil { return "No lock and no verified frontmost target" }
    if background && !allow { return "Global HID input refused in locked/background mode; use AX/pid or explicitly --allow-global." }
    if let p = target, p != front { return "Global HID input refused: frontmost pid \(front) differs from target pid \(p)." }
    if let p = expected, p != front { return "Global HID input refused: --expect-front pid \(p) differs from frontmost pid \(front)." }
    return nil
}
func guardGlobalInput(targetPid: pid_t? = nil, checkDeadline: Bool = true, pointer: CGPoint? = nil) throws {
    let bundle = try validateGlobalRoute(targetPid: targetPid, checkDeadline: checkDeadline)
    let scope = try loadSessionScope()
    try guardSessionScope(bundleId: bundle, scope: scope)
    if let pointer, !scope.allowedBundleIds.isEmpty {
        try guardPointerScope(pointer, scope: scope)
        // Hit testing is synchronous IPC. Recheck the foreground contract
        // and reject a scope change while waiting for the provider.
        let current = try validateGlobalRoute(targetPid: targetPid, checkDeadline: checkDeadline)
        guard current == bundle, try loadSessionScope() == scope else {
            try failPolicy("Pointer target or scope changed during hit testing.", policy: "POINTER_OWNER_CHANGED")
        }
        try guardOngoingAgentMutation()
    }
}

/// Check the foreground contract separately from the app allowlist. HID
/// targets the sampled front app. Activation targets the app being opened.
private func validateGlobalRoute(targetPid: pid_t? = nil, checkDeadline: Bool = true) throws -> String? {
    if commandFocusLock != nil || readLock()?.focusSession != nil {
        try refuseFocusScope("专注期间禁止全局键鼠输入")
    }
    try guardLockFailure(checkDeadline: checkDeadline)
    // A lock removed by another CLI must not keep authorizing a running sequence.
    commandHasLock = !noLock && readLock() != nil
    func deny(_ reason: String, front snapshot: [String: Any]? = nil) throws -> Never {
        let front = snapshot ?? frontmostInfo()
        if !commandHasLock {
            throw XErr(msg: "global input refused: no lock and no verified frontmost target; pass --app/--pid (must be frontmost) or --allow-global; frontmost: \(front["name"] ?? "unknown") (\(front["bundleId"] ?? ""), pid \(front["pid"] ?? -1)); \(reason)", code: 6, policyCode: "GLOBAL_INPUT_REFUSED")
        }
        try refuseGlobal(reason)
    }
    var target = verifiedGlobalTarget ?? commandTargetPid
    if target == nil, let name = explicitGlobalApp {
        guard let app = findApp(name) else { try deny("cannot find intended app \(name)") }
        target = app.processIdentifier
    }
    // Only a caller-supplied --app/--pid authorizes an unlocked global route.
    if commandHasLock { target = targetPid ?? target }
    var expected: pid_t? = nil
    if let name = expectedFrontName {
        guard let a = findApp(name) else { try deny("cannot find --expect-front app \(name)") }
        expected = a.processIdentifier
    }
    // Resolve selectors first (findApp can run the run loop), then sample focus last.
    let front = frontmostInfo(), frontProcess = pid_t(front["pid"] as? Int ?? -1)
    let allow = commandHasLock ? inputPolicy.permitsGlobal : allowGlobalInput
    if let reason = globalInputRefusal(background: commandHasLock && inputPolicy.strict, allow: allow, target: target,
                                       front: frontProcess, expected: expected) { try deny(reason, front: front) }
    if let p = targetPid, p != frontProcess { try deny("frontmost differs from event target pid \(p)", front: front) }
    if let p = target { verifiedGlobalTarget = p }
    return front["bundleId"] as? String
}

/// Activation can change focus with explicit opt-in; otherwise its actual destination
/// must be the already-frontmost named target (an unrelated --app cannot authorize it).
func guardActivation(_ app: NSRunningApplication?) throws {
    _ = try validateGlobalRoute()
    try guardSessionScope(bundleId: app?.bundleIdentifier)
    try guardPointerFree()
    if allowGlobalInput || (commandHasLock && inputPolicy.permitsForeground) { return }
    guard let app = app else {
        let front = frontmostInfo()
        throw XErr(msg: "global input refused: no lock and no verified frontmost target; pass --app/--pid (must be frontmost) or --allow-global; frontmost: \(front["name"] ?? "unknown") (pid \(front["pid"] ?? -1)); cannot verify activation destination", code: 6, policyCode: "GLOBAL_INPUT_REFUSED")
    }
    try guardGlobalInput(targetPid: app.processIdentifier)
}

/// Pure matching helper shared by regular and deep element searches.
func candidateMatches(role: String?, wantedRole: String?, texts: [String], title: String?, contains: Bool) -> Bool {
    if let r = wantedRole, role?.lowercased() != r.lowercased() { return false }
    guard let t = title?.lowercased() else { return true }
    return texts.contains { contains ? $0.lowercased().contains(t) : $0.lowercased() == t }
}

// MARK: - 快速查找元素（一次 IPC 取多个属性，广度优先，找到即停）
struct Query {
    var role: String?, subrole: String?, title: String?, contains = false, index = 1, all = false, limit = 50
    var windowTitle: String?, menu = false, maxNodes = 20000
    var winEl: AXUIElement? = nil   // 锁定模式：只在这个窗口里找
}
func parseQuery() throws -> Query {
    var q = Query()
    q.role = option("--role"); q.subrole = option("--subrole"); q.title = option("--title")
    q.windowTitle = option("--window"); q.contains = flag("--contains"); q.all = flag("--all"); q.menu = flag("--menu")
    if let i = option("--index") { q.index = try legacyAXPositiveInt(i, maximum: LegacyAXBudget.findNodes) }
    if let l = option("--limit") { q.limit = try legacyAXPositiveInt(l, maximum: LegacyAXBudget.findNodes) }
    if let m = option("--max-nodes") { q.maxNodes = try legacyAXPositiveInt(m, maximum: LegacyAXBudget.findNodes) }
    // 位置参数：App [标题]
    if q.title == nil && args.count >= 2 { q.title = args[1] }
    if q.role == nil && q.title == nil && q.subrole == nil { try fail("至少给出 --role、--subrole 或 --title 之一") }
    return q
}
let findAttrs = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, "AXIdentifier", kAXValueAttribute] as CFArray
private let matchDetailAttrs = [kAXEnabledAttribute, kAXFocusedAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray
func searchWindows(_ root: AXUIElement, selected: AXUIElement?) -> [AXUIElement] {
    if let selected { return [selected] }
    var windows = (attr(root, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    if let focused = axElement(attr(root, kAXFocusedWindowAttribute)) {
        windows.removeAll { CFEqual($0, focused) }
        windows.insert(focused, at: 0)
    }
    return windows
}
func clean(_ v: AnyObject?) -> AnyObject? {
    guard let v = v else { return nil }
    if CFGetTypeID(v) == AXValueGetTypeID() { return nil }  // AXValue 在这里只可能是错误占位
    return v
}
func axs(_ v: AnyObject?) -> String? {
    if let x = v as? String { return x.isEmpty ? nil : x }
    if let n = v as? NSNumber { return n.stringValue }
    return nil
}
func axFind(_ appName: String?, _ query: Query, in target: BGTarget? = nil,
            resolved: (AXUIElement, NSRunningApplication)? = nil) throws -> (matches: [[String: Any]], els: [AXUIElement], visited: Int, app: NSRunningApplication) {
    let (root, app) = try resolved ?? axRoot(appName)
    var q = query
    if let target {
        guard let window = target.axWin else { try fail("Cannot resolve the locked AX window", code: 4) }
        q.winEl = window; q.windowTitle = nil
    }
    guard LegacyAXBudget.validFindLimit(q.maxNodes), q.index > 0,
          q.index <= q.maxNodes, q.limit > 0, q.limit <= LegacyAXBudget.findNodes else {
        try fail("AX find budget or index is invalid; search refused.", code: 4)
    }
    var queue: [AXUIElement] = [], admitted = Set<AXUIElement>()
    func admit(_ nodes: [AXUIElement]) throws {
        for node in nodes where admitted.insert(node).inserted {
            guard queue.count < q.maxNodes else { try fail("AX find node budget exhausted; search incomplete.", code: 5) }
            queue.append(node)
        }
    }
    var wins = try boundedLegacyWindows(root, selected: q.winEl, remaining: q.maxNodes)
    if let wt = q.windowTitle { wins = wins.filter { (str($0, kAXTitleAttribute) ?? "").localizedCaseInsensitiveContains(wt) } }
    try admit(wins)
    if q.menu && q.winEl == nil, let mb = try boundedLegacyOptionalElement(root, kAXMenuBarAttribute, operation: "AX find menu") { try admit([mb]) }
    if wins.isEmpty && !q.menu && q.windowTitle == nil { try admit([root]) }
    let sl = q.subrole?.lowercased()
    var head = 0, visited = 0, seen = 0
    var matches: [[String: Any]] = [], els: [AXUIElement] = []
    while head < queue.count {
        try checkCommandDeadline()
        let el = queue[head]; head += 1; visited += 1
        if let target, !sameWindow(el, target) {
            if ProcessInfo.processInfo.environment["XYZLCU_READ_WORKER_SESSION"] != nil {
                try fail("Isolated AX search ownership unavailable; result incomplete.", code: 5)
            }
            continue
        }
        guard let vals = axValues(el, findAttrs), let role = axs(clean(vals[0])) else {
            try fail("AX find metadata unavailable; search incomplete.", code: 5)
        }
        let sub = axs(clean(vals[1]))
        let roleMatches = q.role.map { role.caseInsensitiveCompare($0) == .orderedSame } ?? true
        if roleMatches {
            if q.subrole != nil, !legacyAXReadComplete([vals[1]]) {
                try fail("AX find subrole unavailable; search incomplete.", code: 5)
            }
            if q.title != nil, (q.subrole == nil || sub?.lowercased() == sl),
               !legacyAXReadComplete(Array(vals[2...5])) {
                try fail("AX find title metadata unavailable; search incomplete.", code: 5)
            }
        }
        let texts = vals[2...5].map { axs(clean($0)) }
        var ok = candidateMatches(role: role, wantedRole: q.role, texts: texts.compactMap { $0 }, title: q.title, contains: q.contains)
        if ok, let r = sl, sub?.lowercased() != r { ok = false }
        if ok {
            seen += 1
            if q.all || seen == q.index {
                var m: [String: Any] = ["role": role, "title": (texts.prefix(3).compactMap { $0 }.first ?? texts[3].map { String($0.prefix(80)) } ?? "")]
                if let sub = sub { m["subrole"] = sub }
                let enabled: Bool?, focused: Bool?, rect: [String: Int]?
                if let details = axValues(el, matchDetailAttrs) {
                    enabled = details[0] as? Bool
                    focused = details[1] as? Bool
                    rect = axFrame(details[2], details[3])
                } else {
                    enabled = attr(el, kAXEnabledAttribute) as? Bool
                    focused = attr(el, kAXFocusedAttribute) as? Bool
                    rect = frame(el)
                }
                m["enabled"] = enabled.map { $0 as Any } ?? NSNull()
                m["focused"] = focused.map { $0 as Any } ?? NSNull()
                if let f = rect {
                    m["frame"] = f; m["center"] = ["x": f["x"]! + f["w"]! / 2, "y": f["y"]! + f["h"]! / 2]
                }
                matches.append(m); els.append(el)
                if !q.all || matches.count >= q.limit { break }
            }
        }
        let kids = try boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: q.maxNodes - queue.count, width: LegacyAXBudget.children, operation: "AX find")
        try admit(kids)
    }
    return (matches, els, visited, app)
}
func findOutput(_ r: (matches: [[String: Any]], els: [AXUIElement], visited: Int, app: NSRunningApplication), all: Bool, t0: Date, extra: [String: Any] = [:]) {
    var o: [String: Any] = ["app": r.app.xName ?? "", "pid": Int(r.app.processIdentifier), "visited": r.visited, "ms": Int(Date().timeIntervalSince(t0) * 1000)]
    func rel(_ m: [String: Any]) -> [String: Any] {
        guard coordOrigin != nil else { return m }
        var m = m
        if let f = m["frame"] as? [String: Int] { m["frame"] = relFrame(f) }
        if let c = m["center"] as? [String: Int] { let (x, y) = relPoint(c["x"]!, c["y"]!); m["center"] = ["x": x, "y": y] }
        return m
    }
    if coordOrigin != nil { o["coords"] = "window" }
    if all {
        o["matches"] = r.matches.map(rel)
        // A caller-supplied result cap is not proof of uniqueness or exhaustion.
        o["resultLimitMayTruncate"] = true
    } else { o.merge(rel(r.matches[0])) { a, _ in a } }
    o.merge(extra) { a, _ in a }
    out(o)
}

// MARK: - 不经过键盘事件流的输入：辅助功能写值 / 剪贴板 + 菜单「粘贴」/ 菜单项
// 用途：系统里有卡住的键盘事件监听（event tap）时，合成的键盘事件送不到应用，这些路径完全不走事件流
func axElement(_ v: AnyObject?) -> AXUIElement? {
    guard let v = v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
    return (v as! AXUIElement)
}
func axSettable(_ el: AXUIElement, _ a: String) -> Bool {
    var b: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(el, a as CFString, &b) == .success && b.boolValue
}
func axStringValue(_ el: AXUIElement) -> String? { attr(el, kAXValueAttribute) as? String }
func windowTitle(of el: AXUIElement) -> String? {
    if let w = axElement(attr(el, kAXWindowAttribute)) { return str(w, kAXTitleAttribute) }
    return nil
}
// MARK: - 输入路径健康检查（多条路自动选择）
/// 环境变量。守护进程模式下用客户端随请求转发过来的值（守护进程自己的环境可能是旧的）
var envOverlay: [String: String] = [:]
func envv(_ k: String) -> String? { daemonMode ? envOverlay[k] : ProcessInfo.processInfo.environment[k] }
// 改这个列表时同时改 Sources/client/xyzlcu.c 里的 FORWARDED_ENV
let forwardedEnv = ["XYZLCU_EVENTS_HEALTH", "XYZLCU_TAP_THRESHOLD_MS", "XYZLCU_TYPE_VIA", "XYZLCU_KEY_VIA", "XYZLCU_PROBE", "XYZLCU_PNG", "XYZLCU_PNG_LEVEL", "XYZLCU_BACKGROUND", "XYZLCU_CLICK_HOLD", "XYZLCU_DELAY", "XYZLCU_BATCH_TIMEOUT_MS", "XYZLCU_COMMAND_TIMEOUT_MS", "XYZLCU_READ_ISOLATION_MS", "XYZLCU_CURSOR_HIGHLIGHT", "XYZLCU_KEYBOARD_HIGHLIGHT", "XYZLCU_SPEED", "XYZLCU_OVERLAY_IN_CAPTURE", "XYZLCU_TAKEOVER_GUARD", "XYZLCU_TAKEOVER_PX", "XYZLCU_LOOP_BREAKER", "XYZLCU_MODE"]

struct TapInfo { let pid: pid_t; let process: String; let enabled: Bool; let listenOnly: Bool; let mask: UInt64; let avgMs: Double; let maxMs: Double }
func eventTaps() -> [TapInfo] {
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n)
    guard n > 0 else { return [] }
    var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &list, &n)
    return list.prefix(Int(n)).map { t in
        TapInfo(pid: t.tappingProcess, process: pathOf(t.tappingProcess), enabled: t.enabled, listenOnly: t.options == .listenOnly,
                mask: t.eventsOfInterest, avgMs: Double(t.avgUsecLatency) / 1000, maxMs: Double(t.maxUsecLatency) / 1000)
    }
}
func evBit(_ t: CGEventType) -> UInt64 { 1 << UInt64(t.rawValue) }
let keyboardEventsMask = evBit(.keyDown) | evBit(.keyUp) | evBit(.flagsChanged)
let mouseEventsMask = evBit(.leftMouseDown) | evBit(.leftMouseUp) | evBit(.rightMouseDown) | evBit(.rightMouseUp) |
    evBit(.mouseMoved) | evBit(.leftMouseDragged) | evBit(.scrollWheel)
func tapThresholdMs() -> Double { Double(envv("XYZLCU_TAP_THRESHOLD_MS") ?? "") ?? 1000 }
/// 会挡住输入的监听：已启用、主动拦截（不是只监听）、平均延迟超过阈值（默认 1000 毫秒）
func isBlockingTap(_ t: TapInfo) -> Bool { t.enabled && !t.listenOnly && t.avgMs > tapThresholdMs() }
struct InputHealth {
    var keyboardOK = true, mouseOK = true
    var keyboardBlockedBy: [[String: Any]] = [], mouseBlockedBy: [[String: Any]] = []
    var override: String? = nil
    /// 主动探测耗时（毫秒）；nil = 没探测，-1 = 建不了监听（没有输入监控权限），infinity = 超时
    var keyboardProbeMs: Double? = nil, mouseProbeMs: Double? = nil
    /// 系统统计显示延迟很高、但实测事件能正常走完的监听（统计是历史值，可能早已恢复）
    var staleBlockers: [[String: Any]] = []
    var suspectedTapStats: [[String: Any]] = []
    var at = Date()
    var blockerNames: [String] { keyboardBlockedBy.compactMap { ($0["process"] as? String)?.split(separator: "/").last.map(String.init) } }
}
var cachedHealth: InputHealth? = nil
var forceProbe = false
// Health diagnostics never construct or post keyboard/mouse events.
/// 读取系统事件监听列表判断键盘 / 鼠标事件流是否健康。守护进程里缓存 1.5 秒
/// XYZLCU_EVENTS_HEALTH=bad 可模拟「事件流卡住」（测试备用路径），=good 忽略检测
func inputHealth() -> InputHealth {
    let ov = envv("XYZLCU_EVENTS_HEALTH")?.lowercased()
    if ov == nil, !forceProbe, daemonMode, let h = cachedHealth, Date().timeIntervalSince(h.at) < 1.5 { return h }
    let blocking = eventTaps().filter(isBlockingTap)
    func desc(_ t: TapInfo) -> [String: Any] { ["process": t.process, "pid": Int(t.pid), "avgLatencyMs": t.avgMs] }
    var h = InputHealth()
    h.keyboardBlockedBy = blocking.filter { $0.mask & keyboardEventsMask != 0 }.map(desc)
    h.mouseBlockedBy = blocking.filter { $0.mask & mouseEventsMask != 0 }.map(desc)
    h.keyboardOK = h.keyboardBlockedBy.isEmpty; h.mouseOK = h.mouseBlockedBy.isEmpty
    // 延迟统计是历史值，不能据此认定当前键盘被 Siri 等进程拦截。
    // Historical tap statistics are diagnostic evidence only; no active probes are sent.
    if ov == nil {
        h.suspectedTapStats = h.keyboardBlockedBy + h.mouseBlockedBy
        h.keyboardBlockedBy = []; h.mouseBlockedBy = []; h.keyboardOK = true; h.mouseOK = true
    }
    if ov == "bad" { h.keyboardOK = false; h.mouseOK = false } else if ov == "good" { h.keyboardOK = true; h.mouseOK = true }
    h.override = ov
    if ov == nil { cachedHealth = h }
    return h
}

/// 解析输入目标：给了 --role/--subrole/--title/--id 就按条件找，否则用应用当前的焦点元素。--window 限定所在窗口标题
func inputTarget(_ appName: String?, role: String?, subrole: String?, title: String?, window: String?, index: Int, contains: Bool = false, ref: String? = nil) throws -> (AXUIElement, NSRunningApplication) {
    let scoped = bgMode ? try bgTarget(appHint: appName, titleHint: window) : nil
    let targetName = scoped.map { "pid:\($0.pid)" } ?? appName
    let (root, app) = try axRoot(targetName)
    let el: AXUIElement
    if let ref = ref {
        let checked = try resolveCheckedCompactRef(ref, requireEnabled: false)
        guard axRefsPid == app.processIdentifier else { try fail("--ref belongs to another pid; refresh ax --compact", code: 4) }
        el = checked.1
    } else if role != nil || subrole != nil || title != nil {
        var q = Query(); q.role = role; q.subrole = subrole; q.title = title; q.windowTitle = window; q.index = max(1, index); q.contains = contains
        let r = try axFind(targetName, q, in: scoped, resolved: (root, app))
        guard let e = r.els.first else { try fail("找不到要输入的元素（搜索了 \(r.visited) 个节点）", code: 4) }
        el = e
    } else {
        guard let e = axElement(attr(root, kAXFocusedUIElementAttribute)) else { try fail("没有焦点元素；用 --role/--title 或 --ref 指定输入框", code: 4) }
        el = e
    }
    if let t = scoped {
        guard sameWindow(el, t) else { try fail("Element is outside the locked process/window; refusing input", code: 4) }
    } else if let w = window {
        let wt = windowTitle(of: el) ?? ""
        guard wt.localizedCaseInsensitiveContains(w) else { try fail("焦点元素在窗口「\(wt)」里，不是「\(w)」，已拒绝输入", code: 4) }
    }
    return (el, app)
}

/// A menu paste both reads and writes the shared board. Check both permissions
/// before accessing it, including when paste is the final automatic route.
func guardPasteScope() throws {
    try guardClipboardScope(write: false)
    try guardClipboardScope(write: true)
    try guardPointerFree()
    try guardOngoingAgentMutation()
    try checkCommandDeadline()
}

func snapshotPasteboard() throws -> PasteboardTransaction {
    try guardPasteScope()
    return try PasteboardTransaction(.general, checkpoint: checkCommandDeadline)
}

func restorePasteboard(_ snap: PasteboardTransaction) throws {
    try guardClipboardScope(write: true)
    try snap.restore()
}

/// 菜单路径匹配：每一级可写「编辑|Edit」多个候选；比较时忽略大小写和结尾的 … / ...
func menuNorm(_ s: String) -> String {
    MenuTitlePolicy.normalized(s)
}
var lastMenuWasDisabled = false
func pressMenu(_ appName: String?, _ path: [[String]], beforeDispatch: () throws -> Void = {}) throws -> [String] {
    let resolved = try resolveAXMenu(appName, path)
    _ = try resolved.press(observe: false, beforePress: beforeDispatch)
    return resolved.picked
}
func resolveAXMenu(_ appName: String?, _ path: [[String]], exact: Bool = false,
                   expected: AXMenuOwner? = nil, suggestTitles: Bool = true) throws -> ResolvedAXMenuItem {
    guard LegacyAXBudget.validMenuPath(path) else { try fail("AX menu path budget exceeded; no menu press sent.", code: 4) }
    let root: AXUIElement, owner: AXMenuOwner
    if let expected {
        try requirePermission(.accessibility)
        owner = expected
        root = AXUIElementCreateApplication(owner.pid)
        AXUIElementSetMessagingTimeout(root, 3)
    } else {
        let resolved = try axRoot(appName)
        owner = try AXMenuOwner(app: resolved.1)
        root = resolved.0
    }
    let app = owner.app
    try owner.check()
    guard let bar = try boundedLegacyOptionalElement(root, kAXMenuBarAttribute, operation: "AX menu") else { try fail("这个应用没有菜单栏") }
    try owner.checkBar(bar)
    var remaining = LegacyAXBudget.menuNodes
    func readChildren(_ el: AXUIElement) throws -> [AXUIElement] {
        let items = try boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: remaining,
                                               width: LegacyAXBudget.children, operation: "AX menu", requireCount: true)
        remaining -= items.count
        return items
    }
    var level = try readChildren(bar)
    var picked: [ResolvedAXMenuItem.Component] = []
    var ancestors = Set<AXUIElement>([bar])
    for (i, cands) in path.enumerated() {
        let want = MenuTitlePolicy.Matcher(cands, exact: exact)
        var matches: [ResolvedAXMenuItem.Component] = [], have: [String] = []
        for el in level {
            try checkCommandDeadline()
            let node = try legacyAXMenuMetadata(el, pid: app.processIdentifier)
            guard node.title.utf8.count <= LegacyAXBudget.menuPathBytes else { try fail("Menu title budget exceeded.", code: 5) }
            if suggestTitles && !exact && !node.title.isEmpty && have.count < 30 { have.append(short(node.title)) }
            if want.matches(node.title), !matches.contains(where: { CFEqual($0.element, el) }) {
                guard matches.isEmpty else { try fail("AX menu path is ambiguous; no menu press sent.", code: 4) }
                matches.append(.init(element: el, role: node.role, title: node.title))
            }
        }
        guard let component = matches.first else {
            if exact || !suggestTitles {
                try failPolicy("No matching menu title at level \(i + 1). No menu press sent.",
                               code: 4, policy: "MENU_TITLE_NOT_FOUND")
            }
            try fail("菜单里找不到「\(cands.joined(separator: "|"))」。这一级有：\(have.prefix(30).joined(separator: "、"))", code: 4)
        }
        let hit = component.element
        guard component.role == kAXMenuItemRole || (i == 0 && component.role == kAXMenuBarItemRole) else {
            try fail("Unexpected menu role. No menu press sent.", code: 5)
        }
        guard ancestors.insert(hit).inserted else { try fail("AX menu cycle; no menu press sent.", code: 5) }
        picked.append(component)
        if i == path.count - 1 {
            return ResolvedAXMenuItem(owner: owner, components: picked, item: hit, exact: exact)
        } else {
            // 菜单栏项 / 子菜单项的唯一子元素是 AXMenu，里面才是菜单项
            level = []
            for child in try readChildren(hit) {
                try checkCommandDeadline()
                let node = try legacyAXMenuMetadata(child, pid: app.processIdentifier)
                if node.role == kAXMenuRole {
                    guard ancestors.insert(child).inserted else { try fail("AX menu cycle; no menu press sent.", code: 5) }
                    level += try readChildren(child)
                } else { level.append(child) }
            }
        }
    }
    try fail("Missing menu target.", code: 4)
}
func parseMenuPath(_ s: String, exact: Bool = false) -> [[String]] {
    MenuTitlePolicy.parse(s, exact: exact) ?? []
}
let menuPaste: [[String]] = [["编辑", "Edit"], ["粘贴", "Paste"]]
let menuSelectAll: [[String]] = [["编辑", "Edit"], ["全选", "Select All"]]

/// 用辅助功能直接写文字。replaceAll=false 写 AXSelectedText（在光标处插入 / 替换选中），true 写 AXValue（整体替换）
/// 写完读回 AXValue 核对；返回 nil 表示这条路走不通
/// Rebuild a text insertion only when AX supplies an exact UTF-16 selection range.
func insertedTextValue(_ before: String, _ text: String, location: Int, length: Int) -> String? {
    let value = before as NSString
    guard location >= 0, length >= 0, location <= value.length, length <= value.length - location else { return nil }
    return value.replacingCharacters(in: NSRange(location: location, length: length), with: text)
}
func axSelectionRange(_ el: AXUIElement) -> CFRange? {
    guard let raw = attr(el, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var range = CFRange()
    return AXValueGetValue(raw as! AXValue, .cfRange, &range) ? range : nil
}
/// AX focus changes neither NSRunningApplication activation nor the mouse/global event stream.
@discardableResult
func focusTextElement(_ el: AXUIElement, beforeDispatch: () throws -> Void = {}) throws -> Bool {
    // AX focus belongs only to this process. Never set AXFrontmost, raise, or activate.
    var pid: pid_t = 0
    guard AXUIElementGetPid(el, &pid) == .success, pid > 0 else { return false }
    let app = AXUIElementCreateApplication(pid)
    if let focused = axElement(attr(app, kAXFocusedUIElementAttribute)), CFEqual(focused, el) { return true }
    try beforeDispatch()
    _ = try optionalDeadlineAXSet(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    if let focused = axElement(attr(app, kAXFocusedUIElementAttribute)), CFEqual(focused, el) { return true }
    try beforeDispatch()
    _ = try optionalDeadlineAXSet(app, kAXFocusedUIElementAttribute as CFString, el)
    if let focused = axElement(attr(app, kAXFocusedUIElementAttribute)), CFEqual(focused, el) { return true }
    return false
}
func axWrite(_ el: AXUIElement, _ text: String, replaceAll: Bool) throws -> [String: Any]? {
    _ = try focusTextElement(el)
    let before = axStringValue(el), selection = axSelectionRange(el)
    let expected = replaceAll ? text : before.flatMap { value in selection.flatMap { insertedTextValue(value, text, location: $0.location, length: $0.length) } }
    let caret = replaceAll || expected == nil ? nil : selection.map { $0.location + text.utf16.count }
    func result(_ method: String, _ route: String, _ expected: String?) throws -> [String: Any] {
        var adjustedCaret = false
        for _ in 0..<10 {
            // Insertion offsets are UTF-16 offsets. Canonically equivalent text
            // can occupy a different number of code units in the actual field.
            if let expected, let actual = axStringValue(el),
               (caret == nil ? actual == expected : actual.utf16.elementsEqual(expected.utf16)) {
                if let caret, axSelectionRange(el).map({ $0.location == caret && $0.length == 0 }) != true {
                    // A whole-value write may reset the caret to the end of the field.
                    // Adjust only the selection, once the exact new contents are visible.
                    if !adjustedCaret {
                        adjustedCaret = true
                        var range = CFRange(location: caret, length: 0)
                        if let value = AXValueCreate(.cfRange, &range) {
                            _ = try optionalDeadlineAXSet(el, kAXSelectedTextRangeAttribute as CFString, value)
                        }
                    }
                } else {
                    return ["method": method, "route": route, "verified": true, "length": expected.count]
                }
            }
            sleepMs(10)
        }
        return ["method": method, "route": route, "verified": false, "length": (axStringValue(el) ?? "").count,
                "reason": expected == nil ? "AX does not expose the original value and exact selection; insertion cannot be verified" :
                    adjustedCaret ? "AX text matched, but the insertion caret could not be verified" : "AX text did not match the expected value; no duplicate fallback was sent"]
    }
    if let value = expected {
        if try optionalDeadlineAXSet(el, kAXValueAttribute as CFString, value as CFString) {
            return try result("ax-value", "ax-focus-value", value)
        }
        if axStringValue(el) != before { return try result("ax-value", "ax-focus-value", value) }
    }
    if replaceAll {
        // SelectedText can replace a whole field only after reading back its full selection.
        guard let value = before else { return nil }
        var range = CFRange(location: 0, length: value.utf16.count)
        guard let ax = AXValueCreate(.cfRange, &range),
              try optionalDeadlineAXSet(el, kAXSelectedTextRangeAttribute as CFString, ax),
              axSelectionRange(el).map({ $0.location == 0 && $0.length == value.utf16.count }) == true else { return nil }
    }
    if try optionalDeadlineAXSet(el, kAXSelectedTextAttribute as CFString, text as CFString) {
        return try result("ax-selected-text", "ax-selected-text", expected)
    }
    return axStringValue(el) != before ? try result("ax-selected-text", "ax-selected-text", expected) : nil
}

/// 剪贴板 + 菜单「编辑>粘贴」：不用 cmd+v，不经过键盘事件；结束后恢复剪贴板
func pasteWrite(_ appName: String?, _ el: AXUIElement?, _ text: String, replaceAll: Bool) throws -> [String: Any] {
    // The system pasteboard is shared global state even when AX invokes Paste.
    // Refuse before reading, snapshotting, clearing, or restoring it.
    if inputPolicy.strict && !inputPolicy.permitsGlobal { try refuseGlobal("Shared pasteboard requires --allow-global in locked mode") }
    try guardPasteScope()
    let (_, destination) = try axRoot(appName)
    try guardSessionScope(bundleId: destination.bundleIdentifier)
    do {
        return try pasteWrite("pid:\(destination.processIdentifier)", el, text, replaceAll: replaceAll,
                              snap: snapshotPasteboard())
    } catch let error as PasteboardTransaction.Failure {
        try failPolicy("Clipboard operation stopped (\(error.rawValue)). Inspect the target and clipboard before continuing.",
                       policy: error.rawValue)
    }
}

private func pasteWrite(_ appName: String, _ el: AXUIElement?, _ text: String, replaceAll: Bool,
                        snap: PasteboardTransaction) throws -> [String: Any] {
    var scoped: BGTarget? = nil
    if bgMode {
        let t = try bgTarget(appHint: appName)
        try bgEnsureKeyWindow(t)
        if let el = el, !sameWindow(el, t) { try fail("Paste target is outside the locked window", code: 4) }
        scoped = t
    }
    func verifyFocus() throws {
        guard let el = el else { return }
        let (root, app) = try axRoot(appName)
        var pid: pid_t = 0; AXUIElementGetPid(el, &pid)
        guard pid == app.processIdentifier,
              let focused = axElement(attr(root, kAXFocusedUIElementAttribute)), CFEqual(focused, el) else {
            try fail("Menu paste refused: the requested element is not the target process's focused element", code: 4)
        }
        if let t = scoped { try bgEnsureKeyWindow(t); if !sameWindow(focused, t) { try fail("Paste focus left the locked window", code: 4) } }
    }
    if let el = el { _ = try focusTextElement(el, beforeDispatch: guardPasteScope) }
    try verifyFocus()
    let before = el.flatMap(axStringValue)
    if replaceAll {
        _ = try pressMenu(appName, menuSelectAll) {
            try verifyFocus()
            try guardPasteScope()
        }
        try waitForTask(50)
    }
    try verifyFocus()
    try guardPasteScope()
    try snap.stage(text)
    var attempted = false
    do {
        _ = try pressMenu(appName, menuPaste) {
            try verifyFocus()
            try guardPasteScope()
            try snap.checkOwnership()
            attempted = true
        }
    } catch {
        // A provider can report an error after accepting Paste. Never
        // substitute an old clipboard for a potentially pending action.
        if !attempted { try restorePasteboard(snap) }
        throw error
    }
    // 等应用真正读走剪贴板再恢复，否则会粘贴成旧内容
    var verified = false
    if let el = el {
        let t0 = Date()
        while Date().timeIntervalSince(t0) < 2 {
            if let v = axStringValue(el), replaceAll ? v == text : (v != before && v.contains(text)) { verified = true; break }
            sleepMs(5)
        }
    } else { sleepMs(300) }
    // 没核对上时，菜单动作可能排队到以后才执行；这时不恢复剪贴板，免得以后粘贴出旧内容
    let restore = verified || el == nil
    if restore { try restorePasteboard(snap) }
    else { try snap.checkOwnership() }
    var o: [String: Any] = ["method": "paste-menu", "route": "paste-menu", "verified": verified, "length": (el.flatMap(axStringValue) ?? "").count, "clipboardRestored": restore]
    if !restore { o["note"] = "粘贴没有立即生效，可能会在事件流恢复后才执行；剪贴板里保留了要输入的文字" }
    return o
}

/// 先试辅助功能写值，不行（或 --via paste）再走剪贴板 + 菜单粘贴
func writeText(_ appName: String?, _ el: AXUIElement?, _ text: String, replaceAll: Bool, via: String) throws -> [String: Any] {
    if via == "paste" { return try pasteWrite(appName, el, text, replaceAll: replaceAll) }
    if let el = el, via != "pid", let result = try axWrite(el, text, replaceAll: replaceAll) { return result }
    if via == "ax" { try fail("AXValue / AXSelectedText is not writable; use --via pid with a target text element", code: 4) }
    if bgMode || via == "pid" {
        let t = try bgTarget(appHint: appName, titleHint: bgMode ? nil : el.flatMap(windowTitle))
        guard let el = el, sameWindow(el, t) else { try fail("No text element inside the target window; refusing PID text input", code: 4) }
        try bgEnsureKeyWindow(t)
        guard try focusTextElement(el), let focused = axElement(attr(t.axApp, kAXFocusedUIElementAttribute)), CFEqual(focused, el), sameWindow(focused, t) else {
            try fail("Cannot verify AX focus inside the target window; refusing PID text input", code: 4)
        }
        let before = axStringValue(el)
        var selection = axSelectionRange(el)
        if replaceAll {
            guard let value = before else { try fail("Cannot replace text via PID without a readable value and verifiable full selection", code: 4) }
            var full = CFRange(location: 0, length: value.utf16.count)
            guard let ax = AXValueCreate(.cfRange, &full),
                  try optionalDeadlineAXSet(el, kAXSelectedTextRangeAttribute as CFString, ax),
                  axSelectionRange(el).map({ $0.location == 0 && $0.length == value.utf16.count }) == true else {
                try fail("Cannot verify full-field selection; refusing PID replacement", code: 4)
            }
            selection = full
        }
        let expected = replaceAll ? text : before.flatMap { value in selection.flatMap { insertedTextValue(value, text, location: $0.location, length: $0.length) } }
        try typeTextBG(text, target: t, field: el)
        var verified = false
        for _ in 0..<60 {
            if let expected = expected, axStringValue(el) == expected { verified = true; break }
            sleepMs(10)
        }
        var result: [String: Any] = ["method": "pid-unicode", "route": "pid-keys", "verified": verified, "length": (axStringValue(el) ?? "").count]
        if !verified { result["reason"] = expected == nil ? "AX does not expose the value and exact selection; PID delivery has no acknowledgement" : "Posted Unicode events to the target PID, but AXValue did not match the expected text; the app may ignore background events" }
        return result
    }
    return try pasteWrite(appName, el, text, replaceAll: replaceAll)
}
// MARK: - 多条输入路径：type / key 自动选路
// type：辅助功能写值（ax）→ 键盘事件（events，事件流健康时）→ 直接投递给应用进程（pid）→ 剪贴板 + 菜单「粘贴」（paste）
// key ：键盘事件（events，事件流健康时）→ 按快捷键对应的菜单项（menu）→ 直接投递给应用进程（pid）
let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
/// 等输入框的值变化并包含 text。读不到值时返回 nil（无法核对）
func waitValueChange(_ el: AXUIElement?, from before: String?, contains text: String, ms: Int) -> Bool? {
    guard let el = el, before != nil else { return nil }
    let t0 = Date()
    repeat {
        if let v = axStringValue(el), v != before, v.contains(text) { return true }
        sleepMs(5)
    } while Date().timeIntervalSince(t0) * 1000 < Double(ms)
    return false
}
func jsonText(_ o: Any) -> String {
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]) else { return "\(o)" }
    return String(data: d, encoding: .utf8) ?? "\(o)"
}
func typeChain(_ appOpt: String?, _ text: String, via: String, window: String? = nil) throws -> [String: Any] {
    let via = via == "hid" ? "events" : via
    guard ["auto", "ax", "events", "pid", "paste"].contains(via) else { try fail("--via 只能是 auto、ax、events、pid、paste") }
    if via == "paste" { try guardPasteScope() }
    let h = inputHealth()
    let (root, app) = try axRoot(appOpt)
    try guardSessionScope(bundleId: app.bundleIdentifier)
    // 打开 / 存储面板由另一个进程托管：焦点元素和按键都要发给面板进程，不是应用本身
    let panel = appOpt != nil ? remotePanel(for: app) : nil
    var el = axElement(attr(root, kAXFocusedUIElementAttribute))
    if let pn = panel {
        try guardSessionScope(bundleId: NSRunningApplication(processIdentifier: pn.pid)?.bundleIdentifier)
        let pax = AXUIElementCreateApplication(pn.pid); AXUIElementSetMessagingTimeout(pax, 3)
        el = axElement(attr(pax, kAXFocusedUIElementAttribute))
    }
    let role = el.flatMap { str($0, kAXRoleAttribute) } ?? ""
    // --window：焦点元素必须在标题含该文字的窗口里，否则拒绝输入（防止打进别的文稿）
    if let w = window {
        let wt = el.flatMap(windowTitle(of:)) ?? ""
        guard el != nil, wt.localizedCaseInsensitiveContains(w) else { try fail("焦点元素在窗口「\(wt)」里，不是「\(w)」，已拒绝输入", code: 4) }
    }
    let appKey = "pid:\(app.processIdentifier)"
    var order: [String]
    if via == "auto" {
        order = []
        // 标准文本框总是先走辅助功能（不经过事件流，最快且能核对）；事件流卡住时任何焦点元素都先试一下
        if el != nil && (textRoles.contains(role) || !h.keyboardOK) { order.append("ax") }
        order += h.keyboardOK ? ["events"] : ["pid", "paste"]
    } else { order = [via] }
    var tried: [[String: Any]] = []
    func result(_ path: String, _ verified: Any, _ extra: [String: Any] = [:]) -> [String: Any] {
        var o: [String: Any] = ["ok": true, "path": path, "route": path, "verified": (verified as? Bool) ?? false, "app": app.xName ?? "", "pid": Int(app.processIdentifier),
                                "role": role, "eventsHealthy": h.keyboardOK, "tried": tried]
        if (verified as? Bool) != true { o["reason"] = "No matching AX text readback; event delivery has no acknowledgement" }
        if let pn = panel { o["remotePanel"] = ["pid": Int(pn.pid), "process": pn.name, "windowId": pn.windowId] }
        if let el = el, let w = windowTitle(of: el) { o["window"] = w }
        if !h.keyboardOK { o["blockedBy"] = h.blockerNames }
        if let ov = h.override { o["healthOverride"] = ov }
        o.merge(extra) { a, _ in a }
        return o
    }
    for p in order {
        let before = el.flatMap(axStringValue)
        switch p {
        case "ax":
            guard let el = el else {
                if via == "ax" { try fail("\(app.xName ?? "应用") 没有焦点元素，无法用辅助功能输入", code: 4) }
                tried.append(["path": "ax", "result": "没有焦点元素"]); continue
            }
            if let r = try axWrite(el, text, replaceAll: false) {
                return result(r["route"] as? String ?? "ax-selected-text", r["verified"] ?? false, r)
            } else { tried.append(["path": "ax-selected-text", "result": "AXSelectedText 不可写"]) }
        case "events":
            let (tp, pname) = eventTarget(appOpt, app, panel)
            if tp == nil { try guardGlobalInput(targetPid: appOpt != nil ? app.processIdentifier : nil) }
            keyTargetPid = tp
            try typeText(text); keyTargetPid = nil
            let v = waitValueChange(el, from: before, contains: text, ms: 300)
            return result(pname, v ?? false)
        case "pid":
            // CGEventPostToPid：直接投递到应用进程的事件队列，不经过系统 HID 事件流上的监听
            keyTargetPid = panel?.pid ?? app.processIdentifier
            try typeText(text); keyTargetPid = nil
            let v = waitValueChange(el, from: before, contains: text, ms: 600)
            // A posted PID event has no acknowledgment. Missing readback
            // is not proof of non-delivery; never replay via the pasteboard.
            return result("events-pid", v ?? false, ["note": "PID input already posted; no duplicate fallback sent. Inspect target before retrying."])
        case "paste":
            let r = try pasteWrite(appKey, el, text, replaceAll: false)
            if (r["verified"] as? Bool) == true || el == nil || via == "paste" { return result("paste-menu", r["verified"] ?? false, r) }
            tried.append(["path": "paste-menu", "result": "菜单「粘贴」后内容没变", "clipboardRestored": r["clipboardRestored"] ?? true])
        default: break
        }
    }
    try fail("所有输入路径都没有生效（事件流\(h.keyboardOK ? "正常" : "卡住: " + h.blockerNames.joined(separator: ", "))）。尝试过: \(jsonText(tried))。可用 insert/settext 指定输入框，或 xyzlcu taps 排查", code: 4)
}

/// AXMenuItemCmdGlyph 的取值（Carbon 菜单字形常量），用来匹配回车、删除、方向键等特殊键的快捷键
let menuGlyphs: [String: Int] = ["tab": 2, "enter": 4, "kpenter": 4, "space": 9, "forwarddelete": 10, "return": 11, "delete": 23, "backspace": 23,
    "esc": 27, "escape": 27, "pageup": 98, "left": 100, "right": 101, "home": 102, "up": 104, "end": 105, "down": 106, "pagedown": 107,
    "f1": 111, "f2": 112, "f3": 113, "f4": 114, "f5": 115, "f6": 116, "f7": 117, "f8": 118, "f9": 119, "f10": 120, "f11": 121, "f12": 122]
let menuScanAttrs = [kAXRoleAttribute, kAXTitleAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdVirtualKeyAttribute,
                     kAXMenuItemCmdModifiersAttribute, kAXEnabledAttribute, kAXMenuItemCmdGlyphAttribute] as CFArray
/// 检查完整菜单树，只有唯一匹配且明确可用的快捷键才能派发。
func menuItemForShortcut(_ root: AXUIElement, keyName: String, keycode: CGKeyCode, flags: CGEventFlags,
                         app: NSRunningApplication?, inspect: Bool = false) throws -> ResolvedAXShortcut? {
    var ownerPID: pid_t = 0
    guard AXUIElementGetPid(root, &ownerPID) == .success, ownerPID > 0,
          let app, app.processIdentifier == ownerPID else {
        try fail("AX shortcut menu owner unavailable.", code: 5)
    }
    let owner = try AXMenuOwner(app: app)
    guard !flags.contains(.maskSecondaryFn) else {
        try failPolicy("Menu metadata cannot prove the Fn modifier.", code: 4, policy: "MENU_KEY_UNAVAILABLE")
    }
    guard let bar = try boundedLegacyOptionalElement(root, kAXMenuBarAttribute, operation: "AX shortcut menu") else {
        try owner.check()
        return nil
    }
    try owner.checkBar(bar)
    let query = MenuShortcutPolicy(name: keyName, virtualKey: Int(keycode), glyph: menuGlyphs[keyName],
                                   command: flags.contains(.maskCommand), shift: flags.contains(.maskShift),
                                   option: flags.contains(.maskAlternate), control: flags.contains(.maskControl))
    return try uniqueMenuShortcut(bar, owner: owner, query: query, inspect: inspect)
}
/// --app 的事件路线：普通窗口直接投递给应用进程；应用开着别的进程托管的面板时，
/// 应用在前台就走系统事件流（会进当前的关键窗口 = 面板），不在前台就投递给面板进程
func eventTarget(_ appOpt: String?, _ app: NSRunningApplication, _ panel: (pid: pid_t, name: String, windowId: Int)?) -> (pid_t?, String) {
    guard appOpt != nil else { return (nil, "events-hid") }
    guard let pn = panel else { return (app.processIdentifier, "events-pid") }
    let f = frontPid()
    if f == app.processIdentifier || f == pn.pid { return (nil, "events-hid-panel") }
    return (pn.pid, "events-pid-panel")
}
func keyChain(_ appOpt: String?, _ combos: [String], via: String) throws -> [String: Any] {
    let via = via == "hid" ? "events" : via
    guard ["auto", "events", "menu", "pid"].contains(via) else { try fail("--via 只能是 auto、events、menu、pid") }
    let h = inputHealth()
    let app: NSRunningApplication
    if let a = appOpt { guard let x = findApp(a) else { try fail("找不到应用: \(a)") }; app = x }
    else { guard let x = NSWorkspace.shared.frontmostApplication else { try fail("没有前台应用") }; app = x }
    try guardSessionScope(bundleId: app.bundleIdentifier)
    let panel = appOpt != nil ? remotePanel(for: app) : nil
    let order: [String] = via == "auto" ? (h.keyboardOK ? ["events"] : (panel != nil ? ["pid"] : ["menu", "pid"])) : [via]
    if order.contains("menu") { try combos.forEach(validateMenuCombination) }
    var results: [[String: Any]] = []
    for (i, c) in combos.enumerated() {
        if i > 0 { try waitForTask(stepDelay) }
        try guardOngoingAgentMutation()
        let (k, f, name) = try parseCombo(c)
        var tried: [[String: Any]] = []
        var done: [String: Any]? = nil
        paths: for p in order {
            switch p {
            case "events":
                let (tp, pname) = eventTarget(appOpt, app, panel)
                if tp == nil { try guardGlobalInput(targetPid: appOpt != nil ? app.processIdentifier : nil) }
                keyTargetPid = tp
                try postCombo(k, f); keyTargetPid = nil
                done = ["key": c, "path": pname]
            case "menu":
                let ax = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(ax, 3)
                if let shortcut = try menuItemForShortcut(ax, keyName: name, keycode: k, flags: f, app: app) {
                    var result = try shortcut.press()
                    result["key"] = c
                    result["path"] = "menu"
                    done = result
                } else { tried.append(["path": "menu", "result": "\(app.xName ?? "应用") 的菜单栏里没有快捷键为 \(c) 的菜单项"]) }
            case "pid":
                keyTargetPid = panel?.pid ?? app.processIdentifier
                try postCombo(k, f); keyTargetPid = nil
                done = ["key": c, "path": panel != nil ? "events-pid-panel" : "events-pid", "note": "按键已直接投递给应用进程，无法核对是否生效"]
            default: break
            }
            if done != nil { break paths }
        }
        guard var d = done else {
            try fail("快捷键 \(c) 没有可用路径（事件流\(h.keyboardOK ? "正常" : "卡住")）。尝试过: \(jsonText(tried))。可用 menu \"App\" \"菜单>菜单项\" 指定", code: 4)
        }
        if !tried.isEmpty { d["tried"] = tried }
        results.append(d)
    }
    var o: [String: Any] = ["ok": true, "app": app.xName ?? "", "pid": Int(app.processIdentifier), "eventsHealthy": h.keyboardOK, "keys": results,
                            "route": results.last?["path"] ?? ""]
    if let pn = panel { o["remotePanel"] = ["pid": Int(pn.pid), "process": pn.name, "windowId": pn.windowId] }
    if !h.keyboardOK { o["blockedBy"] = h.blockerNames }
    if let ov = h.override { o["healthOverride"] = ov }
    return o
}
/// 不激活应用，把它的某个窗口设为主窗口（菜单动作作用于主窗口 / 关键窗口）
func setMainWindow(_ appName: String, _ title: String) throws -> String {
    let (root, app) = try axRoot(appName)
    let wins = (attr(root, kAXWindowsAttribute) as? [AXUIElement]) ?? []
    guard let w = wins.first(where: { (str($0, kAXTitleAttribute) ?? "").localizedCaseInsensitiveContains(title) }) else {
        try fail("\(app.xName ?? appName) 没有标题含「\(title)」的窗口", code: 4)
    }
    _ = try optionalDeadlineAXSet(w, kAXMainAttribute as CFString, kCFBooleanTrue)
    _ = try optionalDeadlineAXSet(w, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    return str(w, kAXTitleAttribute) ?? ""
}

// MARK: - 录制 / 回放（只监听的事件监听：不拦截、不修改任何输入，卡住也不会挡键盘）
let recNames: [(String, CGEventType)] = [("leftMouseDown", .leftMouseDown), ("leftMouseUp", .leftMouseUp), ("rightMouseDown", .rightMouseDown),
    ("rightMouseUp", .rightMouseUp), ("otherMouseDown", .otherMouseDown), ("otherMouseUp", .otherMouseUp), ("mouseMoved", .mouseMoved),
    ("leftMouseDragged", .leftMouseDragged), ("rightMouseDragged", .rightMouseDragged), ("otherMouseDragged", .otherMouseDragged),
    ("scrollWheel", .scrollWheel), ("keyDown", .keyDown), ("keyUp", .keyUp), ("flagsChanged", .flagsChanged)]
var recOut: FileHandle? = nil
var recStart: CFAbsoluteTime = 0
var recCount = 0, recSecureSkipped = 0
var recLastMove: CFAbsoluteTime = 0
var recMoves = true
var recTap: CFMachPort? = nil
var recStopReason = ""
func recWrite(_ o: [String: Any]) {
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
    recOut?.write(d); recOut?.write(Data("\n".utf8))
}
func recordEvent(_ type: CGEventType, _ e: CGEvent) {
    guard let name = recNames.first(where: { $0.1 == type })?.0 else { return }
    let now = CFAbsoluteTimeGetCurrent()
    let isKey = type == .keyDown || type == .keyUp || type == .flagsChanged
    if isKey {
        // 密码框等安全输入开启时、或锁屏时，不记录按键
        if IsSecureEventInputEnabled() || screenLocked() { recSecureSkipped += 1; return }
    }
    let isMove = type == .mouseMoved || type == .leftMouseDragged || type == .rightMouseDragged || type == .otherMouseDragged
    if isMove {
        if type == .mouseMoved && !recMoves { return }
        if now - recLastMove < 0.015 { return }  // 移动事件最多约 66 次/秒
        recLastMove = now
    }
    var o: [String: Any] = ["t": Int((now - recStart) * 1000), "type": name]
    let p = e.location
    o["x"] = (p.x * 10).rounded() / 10; o["y"] = (p.y * 10).rounded() / 10
    if isKey {
        o["keycode"] = Int(e.getIntegerValueField(.keyboardEventKeycode)); o["flags"] = e.flags.rawValue
        if type == .keyDown {
            var len = 0; var buf = [UniChar](repeating: 0, count: 8)
            e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &len, unicodeString: &buf)
            if len > 0 { o["chars"] = String(utf16CodeUnits: buf, count: len) }
            if e.getIntegerValueField(.keyboardEventAutorepeat) != 0 { o["repeat"] = true }
        }
    } else if type == .scrollWheel {
        o["dy"] = Int(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)); o["dx"] = Int(e.getIntegerValueField(.scrollWheelEventPointDeltaAxis2))
    } else {
        o["button"] = Int(e.getIntegerValueField(.mouseEventButtonNumber)); o["clicks"] = Int(e.getIntegerValueField(.mouseEventClickState))
        if e.flags.rawValue & 0x00FF0000 != 0 { o["flags"] = e.flags.rawValue }
    }
    recWrite(o); recCount += 1
}
func recordSession(outPath: String, duration: Double, moves: Bool) throws {
    if daemonMode { try fail("record 要在前台进程里运行（不经过守护进程）") }
    if screenLocked() { try fail("屏幕已锁定，拒绝录制", code: 3) }
    if !axTrusted() { try requirePermission(.inputMonitoring) }
    var mask: CGEventMask = 0
    for (_, t) in recNames { mask |= evBit(t) }
    let dir = (outPath as NSString).deletingLastPathComponent
    if !dir.isEmpty { try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }
    guard FileManager.default.createFile(atPath: outPath, contents: nil, attributes: [.posixPermissions: 0o600]),
          let fh = FileHandle(forWritingAtPath: outPath) else { try fail("无法写入: \(outPath)") }
    recOut = fh; recMoves = moves; recCount = 0; recSecureSkipped = 0; recStopReason = ""
    recStart = CFAbsoluteTimeGetCurrent()
    let disp: [[String: Int]] = activeDisplays().map { d in let b = CGDisplayBounds(d); return ["x": Int(b.minX), "y": Int(b.minY), "w": Int(b.width), "h": Int(b.height)] }
    recWrite(["kind": "header", "xyzlcu": version, "startedAt": ISO8601DateFormatter().string(from: Date()), "displays": disp])
    let cb: CGEventTapCallBack = { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = recTap { CGEvent.tapEnable(tap: t, enable: true) }
        } else { recordEvent(type, event) }
        return Unmanaged.passUnretained(event)
    }
    // listenOnly：只看不拦，回调慢了也不会耽误任何输入；只在 record 运行期间存在
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                      eventsOfInterest: mask, callback: cb, userInfo: nil) else {
        fh.closeFile(); recOut = nil; try? FileManager.default.removeItem(atPath: outPath)
        try fail("无法创建只读输入监听，请用 xyzlcu check 查看当前宿主和监听状态。", code: 2)
    }
    recTap = tap
    let src = CFMachPortCreateRunLoopSource(nil, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    var sigs: [DispatchSourceSignal] = []
    for sg in [SIGINT, SIGTERM, SIGHUP] {
        signal(sg, SIG_IGN)
        let d = DispatchSource.makeSignalSource(signal: sg, queue: .main)
        d.setEventHandler { recStopReason = "interrupted"; CFRunLoopStop(CFRunLoopGetMain()) }
        d.resume(); sigs.append(d)
    }
    let timer = Timer(timeInterval: 0.25, repeats: true) { _ in
        if screenLocked() { recStopReason = "screen-locked"; CFRunLoopStop(CFRunLoopGetMain()) }
        else if CFAbsoluteTimeGetCurrent() - recStart >= duration { recStopReason = "duration"; CFRunLoopStop(CFRunLoopGetMain()) }
    }
    RunLoop.main.add(timer, forMode: .common)
    FileHandle.standardError.write("录制中（只监听，不拦截输入）… 最长 \(Int(duration)) 秒，Ctrl-C 提前结束\n".data(using: .utf8)!)
    CFRunLoopRun()
    timer.invalidate()
    CGEvent.tapEnable(tap: tap, enable: false)
    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .commonModes)
    CFMachPortInvalidate(tap); recTap = nil
    for d in sigs { d.cancel() }
    for sg in [SIGINT, SIGTERM, SIGHUP] { signal(sg, SIG_DFL) }
    fh.closeFile(); recOut = nil
    out(["path": outPath, "events": recCount, "durationMs": Int((CFAbsoluteTimeGetCurrent() - recStart) * 1000),
         "stoppedBy": recStopReason, "skippedSecureKeys": recSecureSkipped, "tap": "listenOnly"])
}
func numv(_ o: [String: Any], _ k: String) -> Double? { (o[k] as? NSNumber)?.doubleValue }
func replaySession(path: String, speed: Double, force: Bool, noKeys: Bool) throws {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { try fail("读不到录制文件: \(path)") }
    let evs: [ReplayInputPolicy.Event]
    do {
        evs = try ReplayInputPolicy.plan(text, speed: speed, noKeys: noKeys, check: checkCommandDeadline)
    } catch let failure as ReplayInputPolicy.Failure {
        try failPolicy("Invalid recording or playback speed (\(failure)). No input sent.",
                       code: 4, policy: "REPLAY_INVALID_INPUT")
    }
    let hasKeys = evs.contains { $0.action == .key }
    let hasMouse = evs.contains { $0.action != .key }
    if !evs.isEmpty { try guardPointerFree() }
    if hasMouse {
        let displays = activeDisplays().map(CGDisplayBounds)
        for ev in evs where ev.action != .key {
            try checkCommandDeadline()
            guard ev.action == .scroll || CGMouseButton(rawValue: ev.button) != nil else {
                try failPolicy("Unsupported mouse button. No input sent.", code: 4, policy: "REPLAY_INVALID_INPUT")
            }
            _ = try pointerPosition(x: ev.x, y: ev.y, displays: displays)
        }
    }
    let h = inputHealth()
    if !force {
        // 事件流卡住时回放的事件会排队，以后才一股脑执行，所以默认拒绝
        if hasKeys && !h.keyboardOK { try fail("键盘事件流卡住（\(h.blockerNames.joined(separator: ", "))），回放的按键会排队到以后才执行，已拒绝。加 --force 强制", code: 4) }
        if hasMouse && !h.mouseOK { try fail("鼠标事件流卡住，已拒绝回放。加 --force 强制", code: 4) }
    }
    let t0 = try pointerClockMs()
    var n = 0
    try ReplayInputPolicy.dispatch(evs, waitWhileHolding: { due, held in
        let elapsed = try pointerClockMs() - t0
        try waitForPointer(Int(max(0, Int64(due) - elapsed)), ownedButtons: held)
    }, send: { ev, held in
        if screenLocked() { try fail("屏幕被锁定，回放已停止（已回放 \(n) / \(evs.count) 个事件）", code: 3) }
        guard let type = recNames.first(where: { $0.0 == ev.name })?.1 else {
            try failPolicy("Unknown event type.", code: 4, policy: "REPLAY_INVALID_INPUT")
        }
        let p = CGPoint(x: ev.x, y: ev.y)
        try guardGlobalInput(checkDeadline: !ev.isRelease)
        globalEventsCreated += 1
        var e: CGEvent?
        switch type {
        case .keyDown, .keyUp:
            e = CGEvent(keyboardEventSource: eventSource, virtualKey: ev.keycode, keyDown: type == .keyDown)
            if ev.isRepeat { e?.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
            // 录到的字符（含程序以 Unicode 字符串发出的输入）原样带回去
            if let c = ev.chars, !c.isEmpty {
                let u = Array(c.utf16); e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u)
            }
        case .flagsChanged:
            e = CGEvent(keyboardEventSource: eventSource, virtualKey: ev.keycode, keyDown: true)
            e?.type = .flagsChanged
        case .scrollWheel:
            e = CGEvent(scrollWheelEvent2Source: eventSource, units: .pixel, wheelCount: 2, wheel1: ev.dy, wheel2: ev.dx, wheel3: 0)
            e?.location = p
        default:
            guard let btn = CGMouseButton(rawValue: ev.button) else {
                try failPolicy("Unsupported mouse button.", code: 4, policy: "REPLAY_INVALID_INPUT")
            }
            e = CGEvent(mouseEventSource: eventSource, mouseType: type, mouseCursorPosition: p, mouseButton: btn)
            e?.setIntegerValueField(.mouseEventClickState, value: ev.clicks)
        }
        if let flags = ev.flags { e?.flags = CGEventFlags(rawValue: flags) }
        try post(e, checkDeadline: !ev.isRelease, ownedButtons: ev.action == .up ? held.union([ev.button]) : held)
        if ev.action != .key && ev.action != .scroll { noteAgentPointer(p) }
        n += 1
    }, mayReleaseAfter: mayReleasePointer, releaseHeld: { button, last, held in
        guard !screenLocked(), let btn = CGMouseButton(rawValue: button) else {
            try fail("Cannot safely release the playback pointer.", code: 4)
        }
        let up: CGEventType = button == 0 ? .leftMouseUp : button == 1 ? .rightMouseUp : .otherMouseUp
        try mouse(up, CGPoint(x: last.x, y: last.y), btn, clicks: last.clicks, ownedButtons: held)
    })
    try checkCommandDeadline()
    out(["path": path, "events": n, "ms": try pointerClockMs() - t0, "speed": speed, "keysSkipped": noKeys])
}

// MARK: - 截图
func activeDisplays() -> [CGDirectDisplayID] {
    var n: UInt32 = 0
    CGGetActiveDisplayList(0, nil, &n)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
    CGGetActiveDisplayList(n, &ids, &n)
    // 主屏排第一，与 screencapture -D 1 一致
    let main = CGMainDisplayID()
    return ids.filter { $0 == main } + ids.filter { $0 != main }
}
func pixelsPerPoint(_ did: CGDirectDisplayID) -> Double {
    let b = CGDisplayBounds(did)
    guard let m = CGDisplayCopyDisplayMode(did), b.width > 0 else { return 1 }
    return Double(m.pixelWidth) / Double(b.width)
}
enum ImgFormat: String {
    case png, jpeg, heic
    var ext: String { self == .jpeg ? "jpg" : rawValue }
    static func parse(_ s: String) throws -> ImgFormat {
        switch s.lowercased() {
        case "png": return .png
        case "jpg", "jpeg": return .jpeg
        case "heic", "heif": return .heic
        default: try fail("--format 只支持 png / jpg / heic")
        }
    }
    static func fromPath(_ p: String) -> ImgFormat? {
        switch (p as NSString).pathExtension.lowercased() {
        case "png": return .png
        case "jpg", "jpeg": return .jpeg
        case "heic", "heif": return .heic
        default: return nil
        }
    }
}
/// 已知格式（RGBX、每像素 4 字节）的像素缓冲：PNG 编码和截图差异比较都用它。
/// 保留原图的色彩空间（不做色彩转换，省时间），PNG 里用 iCCP 块带上它的 ICC 描述
final class Pixels {
    let w: Int, h: Int, bpr: Int
    let ctx: CGContext
    let p: UnsafeMutablePointer<UInt8>
    let space: CGColorSpace
    init?(_ img: CGImage) {
        w = img.width; h = img.height; bpr = w * 4
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        space = img.colorSpace.flatMap { $0.model == .rgb && $0.copyICCData() != nil ? $0 : nil } ?? srgb
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bpr,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let d = c.data else { return nil }
        c.interpolationQuality = .none
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx = c; p = d.assumingMemoryBound(to: UInt8.self)
    }
}
/// 多线程 PNG 编码：按行分块，每块独立做 Sub 过滤 + deflate（压缩级别 1），块之间用 Z_SYNC_FLUSH 接起来，
/// 校验和用 adler32_combine 合并。结果是标准的无损 PNG（RGB 8 位、sRGB）。
/// 4112×2658 的整屏：ImageIO 约 160 毫秒，这里约 20 毫秒，文件还小一些。
func fastPNG(_ px: Pixels, level: Int32) -> Data? {
    let w = px.w, h = px.h, base = px.p, bpr = px.bpr
    let bands = min(h, max(1, ProcessInfo.processInfo.activeProcessorCount * 2))
    let rowsPer = (h + bands - 1) / bands
    let nb = (h + rowsPer - 1) / rowsPer          // 实际块数（每块至少一行）
    let rowLen = 1 + w * 3
    var outs = [Data](repeating: Data(), count: nb)
    var adlers = [uLong](repeating: 0, count: nb)
    var lens = [Int](repeating: 0, count: nb)
    var ok = true
    outs.withUnsafeMutableBufferPointer { outP in
    adlers.withUnsafeMutableBufferPointer { adP in
    lens.withUnsafeMutableBufferPointer { lnP in
    DispatchQueue.concurrentPerform(iterations: nb) { b in
        let y0 = b * rowsPer, y1 = min(h, y0 + rowsPer)
        let n = (y1 - y0) * rowLen
        let raw = UnsafeMutablePointer<UInt8>.allocate(capacity: n); defer { raw.deallocate() }
        for y in y0..<y1 {
            let src = base + y * bpr, o = raw + (y - y0) * rowLen
            o[0] = 1   // Sub 过滤
            var pr: UInt8 = 0, pg: UInt8 = 0, pb: UInt8 = 0, j = 1, i = 0
            for _ in 0..<w {
                let r = src[i], g = src[i + 1], bl = src[i + 2]
                o[j] = r &- pr; o[j + 1] = g &- pg; o[j + 2] = bl &- pb
                pr = r; pg = g; pb = bl; i += 4; j += 3
            }
        }
        lnP[b] = n
        adP[b] = adler32(1, raw, uInt(n))
        var zs = z_stream()
        guard deflateInit2_(&zs, level, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { ok = false; return }
        let cap = Int(deflateBound(&zs, uLong(n))) + 64
        let ob = UnsafeMutablePointer<UInt8>.allocate(capacity: cap); defer { ob.deallocate() }
        zs.next_in = raw; zs.avail_in = uInt(n); zs.next_out = ob; zs.avail_out = uInt(cap)
        let r = deflate(&zs, b == nb - 1 ? Z_FINISH : Z_SYNC_FLUSH)
        if (b == nb - 1 && r != Z_STREAM_END) || (b < nb - 1 && r != Z_OK) || zs.avail_in != 0 { ok = false }
        outP[b] = Data(bytes: ob, count: cap - Int(zs.avail_out))
        deflateEnd(&zs)
    }}}}
    guard ok else { return nil }
    var ad = adlers[0]
    for b in 1..<nb { ad = adler32_combine(ad, adlers[b], lens[b]) }
    func be32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)] }
    var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    png.reserveCapacity(outs.reduce(64) { $0 + $1.count })
    func chunk(_ type: String, _ parts: [Data]) {
        png.append(contentsOf: be32(UInt32(parts.reduce(0) { $0 + $1.count })))
        let t = Data(type.utf8)
        var crc = t.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, 4) }
        png.append(t)
        for d in parts {
            crc = d.withUnsafeBytes { crc32(crc, $0.bindMemory(to: UInt8.self).baseAddress, uInt(d.count)) }
            png.append(d)
        }
        png.append(contentsOf: be32(UInt32(crc)))
    }
    chunk("IHDR", [Data(be32(UInt32(w)) + be32(UInt32(h)) + [8, 2, 0, 0, 0])])
    let isSRGB = (px.space.name as String?) == (CGColorSpace.sRGB as String)
    if !isSRGB, let icc = px.space.copyICCData() as Data?, let z = zlibCompress(icc) {
        chunk("iCCP", [Data("ICC Profile".utf8) + [0, 0], z])
    } else {
        chunk("sRGB", [Data([0])])
    }
    chunk("IDAT", [Data([0x78, 0x01])] + outs + [Data(be32(UInt32(ad)))])
    chunk("IEND", [])
    return png
}
func zlibCompress(_ d: Data) -> Data? {
    var n = compressBound(uLong(d.count))
    var o = [UInt8](repeating: 0, count: Int(n))
    let r = d.withUnsafeBytes { compress2(&o, &n, $0.bindMemory(to: UInt8.self).baseAddress, uLong(d.count), 6) }
    return r == Z_OK ? Data(o[0..<Int(n)]) : nil
}
/// 在内存里编码（不落盘）；需要文件时再一次性写出。PNG 默认走上面的多线程编码（XYZLCU_PNG=imageio 改回系统编码器）
func encodeImage(_ img: CGImage, format: ImgFormat, quality: Double, pixels: Pixels? = nil) -> Data? {
    if format == .png, envv("XYZLCU_PNG") != "imageio" {
        let level = Int32(envv("XYZLCU_PNG_LEVEL") ?? "") ?? 1
        if let px = pixels ?? Pixels(img), let d = fastPNG(px, level: max(1, min(9, level))) { return d }
    }
    let type = (format == .png ? "public.png" : format == .jpeg ? "public.jpeg" : "public.heic") as CFString
    let buf = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(buf as CFMutableData, type, 1, nil) else { return nil }
    let props: [CFString: Any] = format == .png ? [:] : [kCGImageDestinationLossyCompressionQuality: quality]
    CGImageDestinationAddImage(dest, img, props as CFDictionary)
    return CGImageDestinationFinalize(dest) ? buf as Data : nil
}
/// --stdout 时的原始图像字节（守护进程里随回复带回客户端）和放到 stderr 的元数据
var binOut: Data? = nil
var binMeta: String? = nil
func scaled(_ img: CGImage, _ s: Double) -> CGImage {
    let w = max(1, Int(Double(img.width) * s)), h = max(1, Int(Double(img.height) * s))
    // 用原图的色彩空间：不做色彩转换，快很多（色彩描述照样跟着图走）
    let space = img.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return img }
    ctx.interpolationQuality = .medium
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage() ?? img
}
// MARK: - 截图差异（--diff）：守护进程记住每个目标上一次的画面，只返回变了的区域
struct PrevFrame {
    let key: String
    let px: Pixels
    let used = DispatchTime.now().uptimeNanoseconds
}
var prevFrames: [String: PrevFrame] = [:]

func baselinePixelBytes(_ frame: PrevFrame) -> Int? {
    ScreenshotBaselineBudget.byteCount(bytesPerRow: frame.px.ctx.bytesPerRow, height: frame.px.h)
}

func commitBaseline(_ frame: PrevFrame) {
    prevFrames[frame.key] = frame
    let entries = prevFrames.values.map {
        ScreenshotBaselineBudget.Entry(key: $0.key, bytes: baselinePixelBytes($0) ?? Int.max, lastUsed: $0.used)
    }
    let retained = ScreenshotBaselineBudget.retainedKeys(entries)
    prevFrames = prevFrames.filter { retained.contains($0.key) }
}
/// 按 32 像素的格子比较，相连（含对角）的变化格子合成一个矩形；矩形太多就合成一个总的外框
func diffRects(_ a: Pixels, _ b: Pixels, tile: Int = 32) -> (rects: [CGRect], changedTiles: Int, totalTiles: Int) {
    let w = b.w, h = b.h, tw = (w + tile - 1) / tile, th = (h + tile - 1) / tile
    var grid = screenshotChangedTiles(previous: a.p, current: b.p, width: w, height: h, tile: tile)
    var rects: [CGRect] = []; var changed = 0
    for start in grid.indices where grid[start] {
        var stack = [start]; grid[start] = false
        var minX = tw, minY = th, maxX = 0, maxY = 0
        while let c = stack.popLast() {
            changed += 1
            let cx = c % tw, cy = c / tw
            minX = min(minX, cx); maxX = max(maxX, cx); minY = min(minY, cy); maxY = max(maxY, cy)
            for dy in -1...1 { for dx in -1...1 {
                let nx = cx + dx, ny = cy + dy
                if nx < 0 || ny < 0 || nx >= tw || ny >= th { continue }
                let k = ny * tw + nx
                if grid[k] { grid[k] = false; stack.append(k) }
            } }
        }
        rects.append(CGRect(x: minX * tile, y: minY * tile, width: min(w, (maxX + 1) * tile) - minX * tile, height: min(h, (maxY + 1) * tile) - minY * tile))
    }
    if rects.count > 12 { rects = [rects.dropFirst().reduce(rects[0]) { $0.union($1) }] }
    return (rects.sorted { $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY }, changed, tw * th)
}
/// 等待回调。在主线程上等时要同时转主运行循环：命令行（不经守护进程）时 ScreenCaptureKit 的回调
/// 需要主运行循环才会到，干等信号量会一直等到超时（实测每次 5 秒）。
func waitSignal(_ sem: DispatchSemaphore, timeout: Double) -> Bool {
    guard Thread.isMainThread else { return sem.wait(timeout: .now() + timeout) == .success }
    let deadline = Date(timeIntervalSinceNow: timeout)
    while sem.wait(timeout: .now() + 0.001) == .timedOut {
        if Date() >= deadline { return false }
        RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.002))
    }
    return true
}
/// A timeout stops work for this screenshot only. Late framework callbacks may
/// publish to their own invocation's result slot but never to request or daemon state.
final class SCKCaptureRequest {
    enum Phase: String { case enumeration, capture, stream }
    private(set) var timedOut = false
    private(set) var denied = false
    private(set) var timeoutPhase: Phase?
    private(set) var providerCode: Int?
    let expectedWindowPID: pid_t?
    var errorMessage: String?
    let timeout: Double
    private var permission = CapturePermissionRequest()

    init(timeout: Double = daemonMode ? 5 : 1.5, expectedWindowPID: pid_t? = nil) {
        self.timeout = timeout
        self.expectedWindowPID = expectedWindowPID
    }

    func accepts(_ window: SCWindow, frame: CGRect) -> Bool {
        guard let expectedWindowPID else { return true }
        guard window.owningApplication?.processID == expectedWindowPID, window.frame == frame else {
            errorMessage = "Window ownership or geometry changed"
            return false
        }
        return true
    }

    func checkPermission() -> Bool {
        if denied { return false }
        let allowed = permission.validate(observeScreenCapturePermission())
        if !allowed { errorMessage = "Screen Recording permission unavailable or changed" }
        return allowed
    }

    func requireCapturePermission() throws {
        if denied { throw windowCaptureDenial() }
        guard checkPermission() else { throw screenCapturePermissionFailure() }
    }

    func recordFailure(_ error: Error?) {
        errorMessage = error?.localizedDescription
        guard let error, isWindowCaptureDenial(error) else { return }
        denied = true
        lastSCKDenied = true
        _ = capturePermissionEpoch.observe(granted: false)
        invalidateScreenCaptureState()
    }

    func recordTimeout(_ message: String, phase: Phase = .capture) {
        timedOut = true
        timeoutPhase = phase
        errorMessage = message
    }

    func receive<Value>(_ timeoutMessage: String, phase: Phase = .capture,
                        start: (@escaping (Value?, Error?) -> Void) -> Void) -> Value? {
        guard !timedOut, !denied else { return nil }
        let signal = DispatchSemaphore(value: 0)
        var result: Value?
        var failure: Error?
        start { value, error in
            result = value
            failure = error
            signal.signal()
        }
        guard waitSignal(signal, timeout: timeout) else {
            recordTimeout(timeoutMessage, phase: phase)
            return nil
        }
        providerCode = failure.map { ($0 as NSError).code }
        recordFailure(failure)
        if failure != nil { return nil }
        return result
    }
}
/// SCShareableContent 取一次要几十毫秒；守护进程里缓存起来复用
var cachedContent: AnyObject? = nil
var cachedAt = Date.distantPast
@available(macOS 13.0, *)
func shareableContent(maxAge: Double, onScreenWindowsOnly: Bool = false, request: SCKCaptureRequest) -> SCShareableContent? {
    guard request.checkPermission() else { return nil }
    // A pinned OCR sample uses fresh metadata without publishing a new cache.
    let mayCache = !onScreenWindowsOnly && request.expectedWindowPID == nil
    if mayCache, maxAge > 0, daemonMode, let c = cachedContent as? SCShareableContent, Date().timeIntervalSince(cachedAt) < maxAge { return c }
    let result: SCShareableContent? = request.receive("ScreenCaptureKit enumeration timed out", phase: .enumeration) { completion in
        SCShareableContent.getExcludingDesktopWindows(onScreenWindowsOnly, onScreenWindowsOnly: onScreenWindowsOnly, completionHandler: completion)
    }
    guard request.checkPermission() else { return nil }
    // A focused query omits desktop and off-screen windows. Only a full result
    // may seed the cache used by explicit window IDs on other Spaces.
    if mayCache, let r = result { cachedContent = r; cachedAt = Date() }
    return result
}
enum Target { case display(CGDirectDisplayID), region(CGDirectDisplayID, CGRect), window(CGWindowID, CGRect) }
/// macOS 13 lacks SCScreenshotManager. A one-frame SCStream uses the identical
/// window-only filter, without capturing a display or using screencapture.
@available(macOS 13.0, *)
final class WindowCaptureFrame: NSObject, SCStreamOutput, SCStreamDelegate {
    let signal = DispatchSemaphore(value: 0)
    private let stateLock = NSLock()
    private var finished = false
    private var image: CGImage?
    private var failure: String?
    private var frameworkError: Error?
    func finish(_ result: CGImage?, _ error: String?, underlying: Error? = nil) {
        stateLock.lock()
        guard !finished else { stateLock.unlock(); return }
        finished = true; image = result; failure = error; frameworkError = underlying
        stateLock.unlock(); signal.signal()
    }
    func result() -> (CGImage?, String?) {
        stateLock.lock(); defer { stateLock.unlock() }; return (image, failure)
    }
    func failureCause() -> Error? {
        stateLock.lock(); defer { stateLock.unlock() }; return frameworkError
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { finish(nil, error.localizedDescription, underlying: error) }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        var captured: CGImage?
        let status = VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &captured)
        guard status == noErr, let captured = captured else { finish(nil, "Unable to decode the window frame (\(status))"); return }
        // macOS 13 has no ignoreShadowsSingleWindow. SCStream.h defines contentRect
        // as points in the output surface and scaleFactor as pixels per point.
        // Crop only the declared content; never assume the surface is shadow-free.
        let info = attachments[0]
        let contentRect: CGRect? = {
            if let dictionary = info[.contentRect] as? [String: Any] { return CGRect(dictionaryRepresentation: dictionary as CFDictionary) }
            return (info[.contentRect] as? NSValue)?.rectValue
        }()
        guard let contentRect = contentRect, let factor = (info[.scaleFactor] as? NSNumber)?.doubleValue,
              factor.isFinite, factor > 0, !contentRect.isEmpty, !contentRect.isNull,
              [contentRect.minX, contentRect.minY, contentRect.width, contentRect.height].allSatisfy({ $0.isFinite }) else {
            finish(nil, "Window content geometry is unavailable; cannot map capture pixels to window coordinates"); return
        }
        let pixels = CGRect(x: contentRect.minX * factor, y: contentRect.minY * factor,
                            width: contentRect.width * factor, height: contentRect.height * factor)
        let bounds = CGRect(x: 0, y: 0, width: captured.width, height: captured.height)
        guard pixels.minX >= -1, pixels.minY >= -1, pixels.maxX <= bounds.maxX + 1, pixels.maxY <= bounds.maxY + 1,
              let cropped = captured.cropping(to: pixels.integral.intersection(bounds)) else {
            finish(nil, "Window content geometry exceeds the capture surface; cannot map pixels safely"); return
        }
        finish(cropped, nil)
    }
}
@available(macOS 13.0, *)
func captureWindowStream(_ target: Target, scale: Double, request: SCKCaptureRequest) -> (CGImage, CGRect)? {
    guard case .window(let wid, let want) = target else { return nil }
    guard !request.timedOut, let content = shareableContent(maxAge: 0, request: request),
          let window = content.windows.first(where: { $0.windowID == wid }) else {
        if request.errorMessage == nil { request.errorMessage = "Target window is not available to ScreenCaptureKit" }; return nil
    }
    guard request.accepts(window, frame: want) else { return nil }
    let rect = window.frame
    if let expected = commandFocusLock, window.owningApplication?.processID != expected.pid { return nil }
    let display = activeDisplays().first { CGDisplayBounds($0).contains(CGPoint(x: rect.midX, y: rect.midY)) } ?? CGMainDisplayID()
    let pixelScale = pixelsPerPoint(display)
    let config = SCStreamConfiguration()
    config.showsCursor = false; config.pixelFormat = kCVPixelFormatType_32BGRA
    config.scalesToFit = true
    config.width = max(1, Int(rect.width * pixelScale * scale)); config.height = max(1, Int(rect.height * pixelScale * scale))
    config.queueDepth = 2; config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    let receiver = WindowCaptureFrame()
    let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: config, delegate: receiver)
    do { try stream.addStreamOutput(receiver, type: .screen, sampleHandlerQueue: DispatchQueue(label: "xyzlcu.window-once")) }
    catch { request.recordFailure(error); return nil }
    guard request.checkPermission() else { return nil }
    stream.startCapture { error in if let error = error { receiver.finish(nil, error.localizedDescription, underlying: error) } }
    defer { stream.stopCapture { _ in } }
    guard waitSignal(receiver.signal, timeout: request.timeout) else {
        request.recordTimeout("ScreenCaptureKit window stream timed out", phase: .stream); return nil
    }
    guard request.checkPermission() else { return nil }
    let (image, error) = receiver.result()
    if let failure = receiver.failureCause() { request.recordFailure(failure); return nil }
    guard let image = image else { request.errorMessage = error ?? "No complete window frame received"; return nil }
    lastCaptureMethod = "screencapturekit-window-stream-once"
    return (image, rect)
}
// MARK: - 常驻截图流（只在守护进程里）
// 同一目标、同一缩放第一次截图走 SCScreenshotManager，同时在后台开一路 SCStream（由 GPU 缩放到目标尺寸）；
// 之后的截图直接取流里最新的一帧（内存里，几毫秒）。同一目标已有原始分辨率的流时，新的缩放先从它缩（vImage），同时开新流。
// 画面不变时流不出新帧、几乎不占资源；闲置 XYZLCU_STREAM_IDLE 秒（默认 20）自动关掉。XYZLCU_STREAM=0 关闭这个功能。
// 预热：设置 XYZLCU_PREWARM=1 时守护进程启动后给主屏开流（XYZLCU_PREWARM_SCALES 默认 "1,0.5"：原始分辨率 + --fast 用的一半），
// 预热的流闲置 XYZLCU_PREWARM_IDLE 秒（默认 600）才关。
// 代价：流开着时菜单栏会一直显示屏幕录制指示；画面变化时每路每秒最多收 60 帧（GPU 拷贝，CPU 很少），原始分辨率一路约占 45 MB 显存/内存。
var lastInputAt = Date.distantPast
var streamsEnabled: Bool { commandFocusLock == nil && daemonMode && ProcessInfo.processInfo.environment["XYZLCU_STREAM"] != "0" }
@available(macOS 14.0, *)
final class LiveStream: NSObject, SCStreamOutput, SCStreamDelegate {
    let key: String, rect: CGRect
    var stream: SCStream?
    let queue = DispatchQueue(label: "xyzlcu.stream")
    // The main command/run-loop owns stream and lastUsed. ScreenCaptureKit
    // callbacks only access the synchronized, single-use frame state.
    private let frames = CaptureFrameState<CVPixelBuffer>()
    var lastUsed = Date()
    var failed: Bool { frames.snapshot().phase != .active }
    init(key: String, rect: CGRect) { self.key = key; self.rect = rect }
    func start(_ filter: SCContentFilter, _ cfg: SCStreamConfiguration) {
        let s = SCStream(filter: filter, configuration: cfg, delegate: self)
        do { try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue) } catch { frames.fail(); return }
        stream = s
        s.startCapture { [weak self] e in if e != nil { self?.frames.fail() } }
    }
    func stop() {
        frames.stop()
        let activeStream = stream
        stream = nil
        activeStream?.stopCapture { _ in }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { frames.fail() }
    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = atts.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        frames.publish(pb)
    }
    /// 最新一帧。刚发过鼠标/键盘事件时，最多再等 maxWait 秒看有没有新帧（画面没变就不会有，直接用旧帧）
    func frame(maxWait: Double, scale: Double = 1) -> CGImage? {
        let deadline = ProcessInfo.processInfo.systemUptime + max(0, maxWait)
        while true {
            let snapshot = frames.snapshot()
            guard snapshot.phase == .active else { return nil }
            let expired = ProcessInfo.processInfo.systemUptime >= deadline
            if let pb = snapshot.frame, snapshot.receivedAt > lastInputAt || expired {
                var img: CGImage?
                VTCreateCGImageFromCVPixelBuffer(pb, options: nil, imageOut: &img)
                let output: CGImage?
                if abs(scale - 1) > 0.001, let i = img {
                    output = vScaled(pb, i, scale) ?? scaled(i, scale)
                } else { output = img }
                guard !failed, let output else { return nil }
                lastUsed = Date()
                return output
            }
            if expired { return nil }
            usleep(2000)
        }
    }
}
/// 直接在流的像素缓冲上用 vImage 缩放（多线程，比 CGContext 重画快）
func vScaled(_ pb: CVPixelBuffer, _ ref: CGImage, _ s: Double) -> CGImage? {
    guard CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_32BGRA else { return nil }
    CVPixelBufferLockBaseAddress(pb, .readOnly); defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
    var src = vImage_Buffer(data: base, height: vImagePixelCount(CVPixelBufferGetHeight(pb)), width: vImagePixelCount(CVPixelBufferGetWidth(pb)),
                            rowBytes: CVPixelBufferGetBytesPerRow(pb))
    let w = max(1, Int(Double(src.width) * s)), h = max(1, Int(Double(src.height) * s)), rb = w * 4
    let out = UnsafeMutableRawPointer.allocate(byteCount: rb * h, alignment: 64)
    var dst = vImage_Buffer(data: out, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: rb)
    guard vImageScale_ARGB8888(&src, &dst, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { out.deallocate(); return nil }
    guard let prov = CGDataProvider(dataInfo: nil, data: out, size: rb * h, releaseData: { _, p, _ in p.deallocate() }) else {
        out.deallocate()
        return nil
    }
    guard let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rb,
                            space: ref.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue),
                            provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
    return img
}
var liveStreams: [String: AnyObject] = [:]
var prewarmKeys: Set<String> = []
var lastCaptureMethod: String? = nil
var streamReaper: Timer? = nil

/// Called only on the command/run-loop owner, never from SCK callbacks.
/// Stop accepting frames synchronously; OS stream teardown is asynchronous.
func invalidateScreenCaptureState() {
    if #available(macOS 14.0, *) {
        for case let stream as LiveStream in liveStreams.values { stream.stop() }
    }
    liveStreams.removeAll()
    stopContinuousLiveStream()
    prewarmKeys.removeAll()
    cachedContent = nil
    cachedAt = .distantPast
    prevFrames.removeAll()
    lastCaptureMethod = nil
}
@available(macOS 14.0, *)
func liveFrame(_ key: String, rect: CGRect, scale: Double = 1) -> CGImage? {
    guard streamsEnabled, let s = liveStreams[key] as? LiveStream else { return nil }
    if s.failed || s.rect != rect { s.stop(); liveStreams[key] = nil; return nil }
    return s.frame(maxWait: Date().timeIntervalSince(lastInputAt) < 1 ? 0.12 : 0, scale: scale)
}
@available(macOS 14.0, *)
func startLiveStream(_ key: String, rect: CGRect, _ filter: SCContentFilter, _ cfg: SCStreamConfiguration, request: SCKCaptureRequest) {
    guard !ocrForceFreshCapture, streamsEnabled, liveStreams[key] == nil, request.checkPermission() else { return }
    // 最多同时 4 路，超出关掉最久没用的（先关非预热的）
    let all = liveStreams.values.compactMap { $0 as? LiveStream }
    let pool = all.filter { !prewarmKeys.contains($0.key) }
    if all.count >= 4, let old = (pool.isEmpty ? all : pool).min(by: { $0.lastUsed < $1.lastUsed }) { old.stop(); liveStreams[old.key] = nil }
    cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
    cfg.queueDepth = 4
    cfg.pixelFormat = kCVPixelFormatType_32BGRA
    let s = LiveStream(key: key, rect: rect)
    guard request.checkPermission() else { return }
    s.start(filter, cfg)
    liveStreams[key] = s
    if streamReaper == nil {
        let idle = Double(ProcessInfo.processInfo.environment["XYZLCU_STREAM_IDLE"] ?? "") ?? 20
        let longIdle = Double(ProcessInfo.processInfo.environment["XYZLCU_PREWARM_IDLE"] ?? "") ?? 600
        streamReaper = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
            guard !liveStreams.isEmpty || cachedContent != nil || !prevFrames.isEmpty else { return }
            guard screenTrusted() else { return }
            for case let s as LiveStream in liveStreams.values where Date().timeIntervalSince(s.lastUsed) > (prewarmKeys.contains(s.key) ? longIdle : idle) || s.failed {
                s.stop(); liveStreams[s.key] = nil
            }
        }
    }
}

/// 常驻流的键（不含缩放：流总是原始分辨率）
func liveKeyOf(_ target: Target) -> (String, CGRect) {
    switch target {
    case .display(let did): return ("d\(did)", CGDisplayBounds(did))
    case .region(let did, let r): return ("r\(did):\(r.minX),\(r.minY),\(r.width),\(r.height)", r)
    case .window(let wid, let r): return ("w\(wid)", r)
    }
}
/// ScreenCaptureKit：14+ 使用 screenshot API / 常驻流，13 的窗口目标使用单帧窗口流。
func captureSCK(_ target: Target, scale: Double, request: SCKCaptureRequest, startOnly: Bool = false, freshProbe: Bool = false) -> (CGImage, CGRect)? {
    guard request.checkPermission() else { return nil }
    guard #available(macOS 14.0, *) else { return startOnly ? nil : captureWindowStream(target, scale: scale, request: request) }
    let (baseKey, liveRect) = liveKeyOf(target)
    let native = abs(scale - 1) < 0.001
    let liveKey = native ? baseKey : baseKey + "@\(scale)"
    // 有这个缩放的常驻流就直接取最新一帧
    if !freshProbe, !ocrForceFreshCapture, let img = liveFrame(liveKey, rect: liveRect) {
        guard request.checkPermission() else { return nil }
        lastCaptureMethod = "screencapturekit-stream"
        return (img, liveRect)
    }
    // 没有，但有原始分辨率的流：先从它缩，同时开这个缩放的流（下次就直接取）
    var bridge: CGImage? = nil
    if !freshProbe, !ocrForceFreshCapture, !native, let img = liveFrame(baseKey, rect: liveRect, scale: scale) { bridge = img }
    func config(_ w: Double, _ h: Double) -> SCStreamConfiguration {
        let c = SCStreamConfiguration()
        c.showsCursor = false; c.captureResolution = .best
        c.width = max(1, Int(w * scale)); c.height = max(1, Int(h * scale))
        return c
    }
    // One fresh window lookup and one capture at most for pinned OCR.
    let attempts = request.expectedWindowPID == nil ? 2 : 1
    for attempt in 0..<attempts {
        if request.timedOut || !request.checkPermission() { return nil }
        // Focus requires a visible, layer-zero window. Resolve it afresh from
        // that smaller set first. The second pass uses the complete SCK list.
        let focusedFirstPass = commandFocusLock != nil && attempt == 0
        let maxAge: Double = commandFocusLock == nil && attempt == 0 ? 30 : 0
        guard let content = shareableContent(maxAge: maxAge, onScreenWindowsOnly: focusedFirstPass, request: request) else {
            if focusedFirstPass && !request.timedOut && !request.denied { continue }
            return nil
        }
        let filter: SCContentFilter, cfg: SCStreamConfiguration, rect: CGRect
        switch target {
        case .display(let did), .region(let did, _):
            guard let d = content.displays.first(where: { $0.displayID == did }) else { continue }
            let b = CGDisplayBounds(did), pps = pixelsPerPoint(did)
            rect = { if case .region(_, let r) = target { return r }; return b }()
            cfg = config(rect.width * pps, rect.height * pps)
            if case .region(_, let r) = target { cfg.sourceRect = CGRect(x: r.minX - b.minX, y: r.minY - b.minY, width: r.width, height: r.height) }
            filter = displayCaptureFilter(display: d, content: content)
        case .window(let wid, let want):
            guard let w = content.windows.first(where: { $0.windowID == wid }) else { request.errorMessage = "Target window is not available to ScreenCaptureKit"; continue }
            guard request.accepts(w, frame: want) else { return nil }
            if let expected = commandFocusLock, w.owningApplication?.processID != expected.pid { return nil }
            let f = w.frame
            if attempt == 0, abs(f.minX - want.minX) > 0.5 || abs(f.minY - want.minY) > 0.5 || abs(f.width - want.width) > 0.5 || abs(f.height - want.height) > 0.5 { continue }
            filter = SCContentFilter(desktopIndependentWindow: w)
            let pps = Double(filter.pointPixelScale)
            cfg = config(w.frame.width * pps, w.frame.height * pps)
            if #available(macOS 14.2, *), commandFocusLock != nil || request.expectedWindowPID != nil {
                cfg.includeChildWindows = false
            }
            // SCStream.h: single-window framing includes shadows unless ignored;
            // disable it so image (0,0) maps to the window frame, not its shadow.
            cfg.ignoreShadowsSingleWindow = true
            cfg.ignoreGlobalClipSingleWindow = true
            cfg.scalesToFit = true
            rect = w.frame
        }
        if startOnly || bridge != nil {
            startLiveStream(liveKey, rect: liveRect, filter, cfg, request: request)
            guard request.checkPermission() else { return nil }
            if let b = bridge { lastCaptureMethod = "screencapturekit-stream+scaled"; return (b, rect) }
            return nil
        }
        guard request.checkPermission() else { return nil }
        let image: CGImage? = request.receive("ScreenCaptureKit capture timed out") { completion in
            SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg, completionHandler: completion)
        }
        guard request.checkPermission() else { return nil }
        if let img = image {
            if !freshProbe { startLiveStream(liveKey, rect: liveRect, filter, cfg, request: request) }
            guard request.checkPermission() else { return nil }
            return (img, rect)
        }
        if attempt == 0 { continue }; return nil
    }
    guard request.checkPermission() else { return nil }
    return bridge.map { ($0, liveRect) }
}
/// 守护进程启动时给主屏开常驻流（不截图，只开流）
func prewarmMainDisplay(_ request: SCKCaptureRequest) {
    guard #available(macOS 14.0, *), streamsEnabled, readLock() == nil, ProcessInfo.processInfo.environment["XYZLCU_PREWARM"] == "1", screenTrusted() else { return }
    let did = CGMainDisplayID()
    let scales = (ProcessInfo.processInfo.environment["XYZLCU_PREWARM_SCALES"] ?? "1,0.5").split(separator: ",")
        .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 > 0 && $0 <= 1 }
    for sc in scales {
        guard request.checkPermission() else { return }
        let base = liveKeyOf(.display(did)).0
        prewarmKeys.insert(abs(sc - 1) < 0.001 ? base : base + "@\(sc)")
        _ = captureSCK(.display(did), scale: sc, request: request, startOnly: true)
    }
}
/// 慢路径：/usr/sbin/screencapture
func captureCLI(_ extra: [String], tmp: String) -> CGImage? {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x"] + extra + ["-t", "png", tmp]
    try? p.run(); p.waitUntilExit()
    defer { try? FileManager.default.removeItem(atPath: tmp) }
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: tmp) as CFURL, nil) else { return nil }
    // 立即解码，否则 defer 删掉临时文件后图像会是全黑
    return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
}
/// 找应用最前面的普通窗口（可按标题过滤）。appName 是 "#窗口号" 时按 windows 列出的 id 找。
/// 锁定 / 后台模式下截图结果里额外带的字段（route、窗口坐标说明）
var screenshotExtra: [String: Any]? = nil
/// Pure selection seam: automatic targeting never chooses helper/off-screen windows.
func rankedCaptureWindows(_ windows: [[String: Any]], pid: Int? = nil, title: String? = nil) -> [[String: Any]] {
    windows.filter { w in
        let r = cgBounds(w)
        return (pid == nil || w[kCGWindowOwnerPID as String] as? Int == pid)
            && (w[kCGWindowLayer as String] as? Int ?? 0) == 0
            && (w[kCGWindowIsOnscreen as String] as? Bool) == true
            && (w[kCGWindowAlpha as String] as? Double ?? 1) > 0
            && r.width >= 40 && r.height >= 40
            && (title == nil || (w[kCGWindowName as String] as? String ?? "").localizedCaseInsensitiveContains(title!))
    }.sorted { a, b in
        let at = !(a[kCGWindowName as String] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let bt = !(b[kCGWindowName as String] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if at != bt { return at }
        let ar = cgBounds(a), br = cgBounds(b)
        let aa = ar.width * ar.height, ba = br.width * br.height
        if aa != ba { return aa > ba }
        return (a[kCGWindowNumber as String] as? Int ?? 0) < (b[kCGWindowNumber as String] as? Int ?? 0)
    }
}
func captureOwnerRanks(_ windows: [[String: Any]]) -> [Int: Int] {
    var ranks: [Int: Int] = [:]
    for (index, w) in rankedCaptureWindows(windows).enumerated() {
        if let pid = w[kCGWindowOwnerPID as String] as? Int, ranks[pid] == nil { ranks[pid] = index }
    }
    return ranks
}
func screenshotSelectorConflicts(explicitWindow: Bool, ownerPid: Int?, targetPid: Int?) -> Bool {
    guard explicitWindow, let pid = targetPid else { return false }
    return ownerPid != pid
}
func appWindow(_ appName: String, title: String?) throws -> (CGWindowID, CGRect, String) {
    let byId: Int? = appName.hasPrefix("#") ? Int(appName.dropFirst()) : nil
    let selected: [String: Any]?
    if let id = byId {
        // Explicit IDs retain support for other Spaces/minimized windows where SCK permits it.
        selected = cgWindowInfo(CGWindowID(id))
    } else {
        guard let app = findApp(appName) else { try fail("找不到应用: \(appName)") }
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        selected = rankedCaptureWindows(list, pid: Int(app.processIdentifier), title: title).first
    }
    if let w = selected {
        let r = cgBounds(w), t = w[kCGWindowName as String] as? String ?? ""
        if r.width >= 2 && r.height >= 2 && (title == nil || t.localizedCaseInsensitiveContains(title!)),
           let num = w[kCGWindowNumber as String] as? Int {
            return (CGWindowID(num), r, t)
        }
    }
    if let id = byId { try fail("没有 id 为 \(id) 的匹配窗口（见 xyzlcu windows）") }
    try fail("\(appName) 没有可截图窗口" + (title.map { "（标题含 \($0)）" } ?? ""))
}

func screenshot(path: String?, scale: Double?, display: Int, region: CGRect?, window: (String, String?)?, format: ImgFormat, quality: Double, forceCLI: Bool,
                base64: Bool = false, toStdout: Bool = false, timing: Bool = false, diff: Bool = false, maxSide: Int? = nil, pendingBaseline: inout PrevFrame?) throws {
    // 一次回复只有一段二进制：run / batch 里第二张 --stdout 图会把第一张覆盖掉，明确报错
    if toStdout && inBatch && (binOut != nil || binMeta != nil) {
        try fail("一次 run / batch 只能有一张 --stdout 图像；多张请给每张 -o 文件，或用 MCP 的 batch 工具（每张图分开返回）")
    }
    let t0 = Date(); var marks: [String: Int] = [:]
    func mark(_ k: String) { marks[k] = Int(Date().timeIntervalSince(t0) * 1000) }
    let s = (scale ?? 1) > 0 ? (scale ?? 1) : 1
    var target: Target
    var cliArgs: [String]
    var rect: CGRect
    var extra: [String: Any] = [:]
    let windowOnly = window != nil
    if windowOnly && forceCLI { try fail("Window screenshots require ScreenCaptureKit; --cli is unavailable for a window target", code: 4) }
    if screenshotExtra?["private"] as? Bool == true && !windowOnly {
        try fail("screenshot --private refuses display capture and display fallback", code: 4)
    }
    if let (app, title) = window {
        let (wid, r, t) = try appWindow(app, title: title)
        target = .window(wid, r); cliArgs = ["-o", "-l", String(wid)]; rect = r
        extra = ["window": t, "windowId": Int(wid)]
    } else if let r = region {
        let did = activeDisplays().first { CGDisplayBounds($0).contains(CGPoint(x: r.midX, y: r.midY)) } ?? CGMainDisplayID()
        target = .region(did, r); rect = r
        cliArgs = ["-R", "\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))"]
    } else {
        let displays = activeDisplays()
        guard display >= 1 && display <= displays.count else { try fail("没有第 \(display) 块显示器（共 \(displays.count) 块，见 xyzlcu displays）") }
        let did = displays[display - 1]
        target = .display(did); rect = CGDisplayBounds(did); cliArgs = ["-D", String(display)]
        extra["display"] = display
    }
    var method = "screencapturekit"
    var img: CGImage? = nil
    lastCaptureMethod = nil
    let request = SCKCaptureRequest()
    mark("resolved")
    if let expected = commandFocusLock {
        guard case .window(let wid, _) = target, wid == expected.windowId else { try refuseFocusScope("仅支持专注窗口截图。") }
        try verifyFocusTarget(expected)
    }
    try request.requireCapturePermission()
    if !forceCLI, let (i, currentRect) = captureSCK(target, scale: s, request: request) { img = i; rect = currentRect; method = lastCaptureMethod ?? method }
    try request.requireCapturePermission()
    if windowOnly && img != nil { lastSCKDenied = false }
    if img == nil && windowOnly {
        try fail("Window-only ScreenCaptureKit capture failed: \(request.errorMessage ?? "target window unavailable"). No display crop or CLI fallback was used; minimized windows and other Spaces depend on macOS availability.", code: 2)
    }
    if img == nil {
        method = "screencapture"
        img = captureCLI(cliArgs, tmp: NSTemporaryDirectory() + "xyzlcu-raw-\(getpid()).png")
        if let i = img, s != 1 { img = scaled(i, s); method += "+scaled" }
    }
    try request.requireCapturePermission()
    mark("captured")
    if let expected = commandFocusLock { try verifyFocusTarget(expected) }
    guard let captured = img else { try fail("截图失败，请检查目标窗口或显示器是否可用。", code: 2) }
    let longest = max(captured.width, captured.height)
    let cg0 = maxSide.map { $0 < longest ? scaled(captured, Double($0) / Double(longest)) : captured } ?? captured
    // 锁屏时截图全黑；没有屏幕录制权限时只能拍到桌面和菜单栏
    let pps0 = rect.width > 0 ? Double(cg0.width) / Double(rect.width) : 1
    let coordinateOrigin = windowOnly ? CGPoint.zero : rect.origin
    var o: [String: Any] = ["pixelWidth": cg0.width, "pixelHeight": cg0.height,
         "originX": Int(coordinateOrigin.x), "originY": Int(coordinateOrigin.y), "pointWidth": Int(rect.width), "pointHeight": Int(rect.height),
         "pixelsPerPoint": pps0, "method": method, "screenLocked": screenLocked(),
         "note": "全局点坐标 x = originX + x_pixel / pixelsPerPoint，y = originY + y_pixel / pixelsPerPoint"]
    if windowOnly {
        o["coords"] = "window"; o["route"] = "sck-window"; o["verified"] = true
        o["verification"] = "Captured pixels from the selected ScreenCaptureKit window filter; application content is not semantically verified"
        o["windowFrame"] = ["x": rect.minX, "y": rect.minY, "w": rect.width, "h": rect.height]
        o["note"] = "Window-relative points: x = originX + x_pixel / pixelsPerPoint, y = originY + y_pixel / pixelsPerPoint. windowFrame is in global points."
    }
    o.merge(extra) { a, _ in a }
    if let e = screenshotExtra { o.merge(e) { _, b in b }; o["captureMethod"] = method }
    var cg = cg0
    var px: Pixels? = nil
    if diff {
        // 和这个目标上一次 --diff 的画面比：没变就不出图；变了只出变化区域的外框（坐标照样按上面的公式换算）
        var key = (commandFocusLock?.focusSession ?? "") + liveKeyOf(target).0 + "@\(s)"
        if let maxSide, maxSide < longest { key += "/max-side=\(maxSide)" }
        guard let cur = Pixels(cg0) else { try fail("截图差异：无法读取像素") }
        var d: [String: Any] = [:]
        if let prev = prevFrames[key], prev.px.w == cur.w, prev.px.h == cur.h {
            let r = diffRects(prev.px, cur)
            d["changedPercent"] = NSDecimalNumber(string: String(format: "%.1f", Double(r.changedTiles) / Double(max(1, r.totalTiles)) * 100))
            func pt(_ q: CGRect) -> [String: Any] {
                ["x": Double(coordinateOrigin.x) + Double(q.minX) / pps0, "y": Double(coordinateOrigin.y) + Double(q.minY) / pps0,
                 "w": Double(q.width) / pps0, "h": Double(q.height) / pps0]
            }
            d["changed"] = !r.rects.isEmpty
            d["rects"] = r.rects.map(pt)
            d["pixelRects"] = r.rects.map { ["x": Int($0.minX), "y": Int($0.minY), "w": Int($0.width), "h": Int($0.height)] }
            if let first = r.rects.first {
                let bb = r.rects.dropFirst().reduce(first) { $0.union($1) }
                if let c = cg0.cropping(to: bb) {
                    cg = c
                    let q = pt(bb)
                    o["originX"] = q["x"]; o["originY"] = q["y"]; o["pointWidth"] = q["w"]; o["pointHeight"] = q["h"]
                    o["pixelWidth"] = c.width; o["pixelHeight"] = c.height
                    d["crop"] = ["x": Int(bb.minX), "y": Int(bb.minY), "w": Int(bb.width), "h": Int(bb.height)]
                }
            } else {
                o["pixelWidth"] = 0; o["pixelHeight"] = 0
            }
        } else {
            d["changed"] = true; d["baseline"] = true
            d["note"] = daemonMode ? "第一次（或尺寸变了）：返回整张图作为基准" : "不经过守护进程时没有上一张图可比，总是返回整张图（先 xyzlcu serve）"
            px = cur
        }
        if daemonMode { pendingBaseline = PrevFrame(key: key, px: cur) }
        o["diff"] = d
        mark("diffed")
        if d["changed"] as? Bool == false {
            try request.requireCapturePermission()
            if timing { mark("total"); o["timingMs"] = marks }
            appendLatencySample(.init(command: "screenshot",
                                      observeMs: marks["resolved"].map(Double.init),
                                      transportMs: 0,
                                      dispatchMs: marks["captured"].map(Double.init),
                                      appResponseMs: marks["encoded"].map(Double.init),
                                      verifyMs: marks["written"].map(Double.init),
                                      totalMs: marks["total"].map(Double.init) ?? Double(Int(Date().timeIntervalSince(t0) * 1000))))
            if toStdout {
                let evidence = contentionEvidence(o)
                if assertNoContention && contentionAssertFailed { try fail("contention detected", code: 6) }
                let meta = (try? JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                if outBuf != nil { binOut = nil; binMeta = meta } else { FileHandle.standardError.write((meta + "\n").data(using: .utf8)!) }
                return
            }
            out(o); return
        }
    }
    guard let data = encodeImage(cg, format: format, quality: quality, pixels: px) else {
        try fail("图像编码失败（\(format.rawValue)）", code: 2)
    }
    mark("encoded")
    try request.requireCapturePermission()
    if let path = path {
        do { try data.write(to: URL(fileURLWithPath: path)) } catch { try fail("写不了文件 \(path): \(error.localizedDescription)") }
        mark("written")
    }
    try request.requireCapturePermission()
    if request.timedOut && (method == "screencapture" || method == "screencapture+scaled") {
        o["warning"] = "ScreenCaptureKit 没有响应，已改用 screencapture（较慢）。守护进程在运行时用 XYZLCU_DAEMON=0 截图会这样，去掉它走守护进程即可"
    }
    o.merge(extra) { a, _ in a }
    o["format"] = format.rawValue; o["bytes"] = data.count
    if let path = path { o["path"] = path }
    if timing { mark("total"); o["timingMs"] = marks }
    appendLatencySample(.init(command: "screenshot",
                              observeMs: marks["resolved"].map(Double.init),
                              transportMs: 0,
                              dispatchMs: marks["captured"].map(Double.init),
                              appResponseMs: marks["encoded"].map(Double.init),
                              verifyMs: marks["written"].map(Double.init),
                              totalMs: marks["total"].map(Double.init) ?? Double(Int(Date().timeIntervalSince(t0) * 1000))))
    if toStdout {
        let evidence = contentionEvidence(o)
        if assertNoContention && contentionAssertFailed { try fail("contention detected", code: 6) }
        let meta = (try? JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys])).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        // 输出被收集时（守护进程 / MCP）随回复带回，否则直接写标准输出
        if outBuf != nil { binOut = data; binMeta = meta } else {
            FileHandle.standardOutput.write(data)
            FileHandle.standardError.write((meta + "\n").data(using: .utf8)!)
        }
        return
    }
    if base64 { o["base64"] = data.base64EncodedString() }
    out(o)
}

// MARK: - 后台 / 锁定窗口模式（background / window-locked）
// 目标：只操作一个窗口，不动真实鼠标（从不 CGWarpMouseCursorPosition）、不激活应用、不经过系统 HID 事件流。
// 路线：截图 = ScreenCaptureKit 只截这个窗口（被挡住也行）；点击 = 命中测试 + AXPress / AX 动作，
// 不行再 CGEventPostToPid（坐标换成全局点）；输入 = AX 写值 / 选中文字，不行再 PostToPid；按键 = PostToPid（或 --via menu）。
// 锁定状态存在 ~/.xyzlcu/lock.json（守护进程、CLI、MCP 共用），坐标在锁定模式下都是相对窗口左上角的点坐标。
struct LockInfo {
    var pid: pid_t
    var app: String
    var bundleId: String
    var windowId: CGWindowID
    var title: String
    var at: Double
    var unsafe = false
    var focusSession: String? = nil
    var processStart: String? = nil
    var borderRequested = false
    var borderPID: pid_t? = nil
    var borderStart: String? = nil
}
func lockPath() -> String { laneLockPath() }
var volatileLockFailure = false
func lockFailed() -> Bool {
    if volatileLockFailure { return true }
    guard let d = FileManager.default.contents(atPath: lockPath()),
          let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
    return j["state"] as? String == "lock-failed"
}
func focusFailed() -> Bool {
    guard let data = FileManager.default.contents(atPath: lockPath()),
          let record = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
    return record["state"] as? String == "lock-failed" && record["source"] as? String == "focus"
}
func guardLockFailure(checkDeadline: Bool = true) throws {
    if checkDeadline { try checkCommandDeadline() }
    if lockFailed() { throw XErr(msg: "input refused: previous lock failed; unlock or successfully lock a target first", code: 6, policyCode: "LOCK_FAILED") }
}
func writeLockFailure(fromFocus: Bool = false) throws {
    volatileLockFailure = true
    let p = lockPath()
    try FileManager.default.createDirectory(atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var record: [String: Any] = ["state": "lock-failed", "at": Date().timeIntervalSince1970]
    if fromFocus { record["source"] = "focus" }
    let data = try JSONSerialization.data(withJSONObject: record)
    try publishPrivateRecord(data, to: p)
    volatileLockFailure = false // The file is shared with CLI, daemon and MCP.
}
func readLock() -> LockInfo? { readLock(at: lockPath()) }
func readLock(at path: String) -> LockInfo? {
    guard let d = FileManager.default.contents(atPath: path),
          let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
          let pid = j["pid"] as? Int, pid > 0, pid <= Int(Int32.max),
          let wid = j["windowId"] as? Int, wid > 0, wid <= Int(UInt32.max) else { return nil }
    let session = j["focusSession"] as? String
    if j["focusSession"] != nil {
        guard let session, UUID(uuidString: session) != nil, j["processStart"] is String,
              j["borderRequested"] is Bool, j["unsafe"] as? Bool == false else { return nil }
    }
    return LockInfo(pid: pid_t(pid), app: j["app"] as? String ?? "", bundleId: j["bundleId"] as? String ?? "", windowId: CGWindowID(wid),
                    title: j["title"] as? String ?? "", at: j["at"] as? Double ?? 0, unsafe: j["unsafe"] as? Bool ?? false,
                    focusSession: session, processStart: j["processStart"] as? String, borderRequested: j["borderRequested"] as? Bool ?? false,
                    borderPID: j["borderPID"] as? Int32, borderStart: j["borderStart"] as? String)
}
func writeLock(_ l: LockInfo?) throws {
    let p = lockPath()
    guard let l = l else {
        if FileManager.default.fileExists(atPath: p) { try FileManager.default.removeItem(atPath: p) }
        releaseLaneWindow()
        volatileLockFailure = false; return
    }
    try admitLaneWindow(pid: l.pid, windowId: l.windowId)
    try? FileManager.default.createDirectory(atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var o: [String: Any] = ["pid": Int(l.pid), "app": l.app, "bundleId": l.bundleId, "windowId": Int(l.windowId), "title": l.title, "at": l.at, "unsafe": l.unsafe]
    if let session = l.focusSession {
        o["focusSession"] = session
        o["processStart"] = l.processStart
        o["borderRequested"] = l.borderRequested
        o["borderPID"] = l.borderPID
        o["borderStart"] = l.borderStart
    }
    guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) else { try fail("写不了锁定文件") }
    do {
        try publishPrivateRecord(d, to: p)
        volatileLockFailure = false
    } catch { try fail("Cannot persist window lock: \(error)") }
}
/// 这一条命令是不是后台模式：--background / XYZLCU_BACKGROUND=1 / 有锁定（--no-lock 跳过锁定）
// Shared policy: overrides are command-local; only an explicitly unsafe lock persists relaxation.
struct InputPolicy {
    var background = false
    var unsafeLock = false
    var allowGlobal = false
    var allowForeground = false
    var strict: Bool { background && !unsafeLock }
    var permitsGlobal: Bool { !strict || allowGlobal || allowForeground }
    var permitsForeground: Bool { !strict || allowForeground }
}
var inputPolicy = InputPolicy()
var bgMode = false, allowForeground = false, noLock = false
var bgFront0: pid_t = 0, bgCur0: CGPoint = .zero, bgBt0 = Date()
func bgOut(_ t: BGTarget, _ route: String, _ extra: [String: Any] = [:]) { out(bgResult(t, route: route, front0: bgFront0, cur0: bgCur0, t0: bgBt0, extra)) }
/// 本条命令解析出来的后台目标窗口
final class BGTarget {
    let pid: pid_t, app: NSRunningApplication?, appName: String, windowId: CGWindowID
    let frame: CGRect, title: String, locked: Bool
    private let exactAXWindow: Bool

    init(pid: pid_t, app: NSRunningApplication?, appName: String, windowId: CGWindowID,
         frame: CGRect, title: String, locked: Bool, exactAXWindow: Bool = false) {
        self.pid = pid; self.app = app; self.appName = appName; self.windowId = windowId
        self.frame = frame; self.title = title; self.locked = locked; self.exactAXWindow = exactAXWindow
    }

    // A window-only capture uses the metadata above without creating or messaging AX elements.
    private(set) lazy var axApp: AXUIElement = {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 3)
        return root
    }()
    private(set) lazy var axWin: AXUIElement? = {
        guard let window = axWindowFor(axApp, windowId, frame: frame, title: title) else { return nil }
        return exactAXWindow && axWindowId(window) != windowId ? nil : window
    }()
}
var bgCaptureOnly = false
/// 后台 AX 读写（type / ax / value）可以作用于别的桌面空间上的窗口：辅助功能不要求窗口在当前屏幕上
var bgAllowOffscreenAX = false
var bgCache: BGTarget? = nil
// A command keeps the exact session it started with, even if another process
// stops focus or replaces the lock while AX/SCK is resolving the window.
var commandFocusLock: LockInfo?

func refuseFocusScope(_ message: String) throws -> Never {
    throw XErr(msg: message, code: 6, policyCode: "FOCUS_SCOPE_REFUSED")
}

func verifyFocusTarget(_ expected: LockInfo, checkDeadline: Bool = true) throws {
    if checkDeadline { try checkCommandDeadline() }
    try verifyNamedMutationForeground()
    guard let session = expected.focusSession, let current = readLock(),
          current.focusSession == session, current.windowId == expected.windowId,
          current.pid == expected.pid,
          focusTargetAdmitted(expected, restoreRequested: unminimizeRestoreFlag) else {
        throw XErr(msg: "专注窗口已关闭、不可见或会话已更改。用 focus status 查看状态。",
                   code: 4, policyCode: "FOCUS_TARGET_UNAVAILABLE")
    }
}
typealias AXGetWindowFn = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
let axGetWindow: AXGetWindowFn? = {
    guard let h = dlopen(nil, RTLD_NOW), let s = dlsym(h, "_AXUIElementGetWindow") else { return nil }
    return unsafeBitCast(s, to: AXGetWindowFn.self)
}()
func axWindowId(_ el: AXUIElement) -> CGWindowID? {
    guard let f = axGetWindow else { return nil }
    var w: CGWindowID = 0
    return f(el, &w) == .success && w != 0 ? w : nil
}
func cgWindowInfo(_ wid: CGWindowID) -> [String: Any]? {
    let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], wid) as? [[String: Any]] ?? []
    if let hit = list.first(where: { ($0[kCGWindowNumber as String] as? Int) == Int(wid) }) { return hit }
    let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    return all.first { ($0[kCGWindowNumber as String] as? Int) == Int(wid) }
}
func cgBounds(_ w: [String: Any]) -> CGRect {
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    return CGRect(x: b["X"] as? Double ?? 0, y: b["Y"] as? Double ?? 0, width: b["Width"] as? Double ?? 0, height: b["Height"] as? Double ?? 0)
}
/// 应用里和 CGWindowID 对应的 AX 窗口：先用 _AXUIElementGetWindow，读不到再按位置 + 尺寸 + 标题比对
func axWindowFor(_ axApp: AXUIElement, _ wid: CGWindowID, frame r: CGRect, title: String) -> AXUIElement? {
    var wins = (try? boundedLegacyAttribute(axApp, kAXWindowsAttribute, remaining: LegacyAXBudget.children,
                                            width: LegacyAXBudget.children, operation: "AX window resolution")) ?? []
    guard (try? checkCommandDeadline()) != nil else { return nil }
    // 别的桌面空间上的窗口可能不在 AXWindows 里，但仍是应用的焦点 / 主窗口
    for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
        if let w = axElement(attr(axApp, name)), !wins.contains(where: { CFEqual($0, w) }) { wins.append(w) }
    }
    if wins.isEmpty { return nil }
    var exact: [AXUIElement] = [], geometric: [AXUIElement] = [], seen = Set<AXUIElement>()
    var pid: pid_t = 0
    guard AXUIElementGetPid(axApp, &pid) == .success, pid > 0 else { return nil }
    for w in wins where seen.insert(w).inserted {
        guard (try? checkCommandDeadline()) != nil else { return nil }
        var owner: pid_t = 0
        guard AXUIElementGetPid(w, &owner) == .success, owner == pid else { return nil }
        if let id = axWindowId(w) {
            if id == wid { exact.append(w) }
            continue
        }
        if let f = frame(w), abs(Double(f["x", default: 0]) - r.minX) < 2,
           abs(Double(f["y", default: 0]) - r.minY) < 2,
           abs(Double(f["w", default: 0]) - r.width) < 2,
           abs(Double(f["h", default: 0]) - r.height) < 2,
           title.isEmpty || str(w, kAXTitleAttribute) == title { geometric.append(w) }
    }
    if !exact.isEmpty { return exact.count == 1 ? exact[0] : nil }
    return geometric.count == 1 ? geometric[0] : nil
}
/// 选一个应用的窗口（layer 0，可以被挡住，不能是最小化的）
func pickWindow(_ app: NSRunningApplication, title: String?, id: Int?) throws -> (CGWindowID, CGRect, String) {
    let options: CGWindowListOption = bgCaptureOnly ? [.optionAll, .excludeDesktopElements] : [.optionOnScreenOnly, .excludeDesktopElements]
    let list = (CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]) ?? []
    var candidates = id == nil ? rankedCaptureWindows(list, pid: Int(app.processIdentifier), title: title) : list
    if id == nil, bgAllowOffscreenAX, candidates.isEmpty {
        // 没有在当前屏幕上的窗口：退回到别的桌面空间上的窗口（最小化的稍后用 AXMinimized 排除）
        candidates = list.filter { w in
            (w[kCGWindowOwnerPID as String] as? Int) == Int(app.processIdentifier)
                && (w[kCGWindowLayer as String] as? Int ?? 0) == 0
                && (w[kCGWindowAlpha as String] as? Double ?? 1) > 0
                && cgBounds(w).width >= (unminimizeRestoreFlag ? 1 : 40) && cgBounds(w).height >= (unminimizeRestoreFlag ? 1 : 40)
                && (title == nil || (w[kCGWindowName as String] as? String ?? "").localizedCaseInsensitiveContains(title!))
        }.sorted { a, b in
            let at = !(a[kCGWindowName as String] as? String ?? "").isEmpty, bt = !(b[kCGWindowName as String] as? String ?? "").isEmpty
            if at != bt { return at }
            let ar = cgBounds(a), br = cgBounds(b)
            return ar.width * ar.height > br.width * br.height
        }
    }
    for w in candidates {
        let num = w[kCGWindowNumber as String] as? Int ?? 0
        if let id = id, num != id { continue }
        guard (w[kCGWindowOwnerPID as String] as? Int) == Int(app.processIdentifier), (w[kCGWindowLayer as String] as? Int ?? 0) == 0 else { continue }
        let t = w[kCGWindowName as String] as? String ?? ""
        if let want = title, !t.localizedCaseInsensitiveContains(want) { continue }
        let r = cgBounds(w)
        let minDim: CGFloat = unminimizeRestoreFlag ? 1 : 40
        if r.width < minDim || r.height < minDim { continue }
        return (CGWindowID(num), r, t)
    }
    if let id = id { try fail("\(app.xName ?? "应用") 没有 id 为 \(id) 的可见窗口（见 xyzlcu windows）", code: 4) }
    try fail("\(app.xName ?? "应用") 没有可见窗口" + (title.map { "（标题含「\($0)」）" } ?? "") + "；最小化的窗口截不到也点不到", code: 4)
}
/// 解析后台目标：锁定 > --app [--window-title]（只在后台模式下用）
/// A focus binding has already proven the exact PID, process birth and CG
/// window. An explicit pid: selector is an equality assertion on that binding,
/// not a new LaunchServices lookup which can transiently fail under load.
private func scopedAppHintMatches(_ hint: String, pid: pid_t) -> Bool {
    if commandFocusLock != nil, hint.hasPrefix("pid:") {
        guard let supplied = Int32(hint.dropFirst(4)), supplied > 0 else { return false }
        return supplied == pid
    }
    return findApp(hint)?.processIdentifier == pid
}

func bgTarget(appHint: String? = nil, titleHint: String? = nil, windowIdHint: Int? = nil) throws -> BGTarget {
    if let expected = commandFocusLock { try verifyFocusTarget(expected) }
    if let c = bgCache {
        if let p = commandTargetPid, p != c.pid { try fail("PID conflicts with the target window", code: 4) }
        if let hint = appHint { guard scopedAppHintMatches(hint, pid: c.pid) else { try fail("App conflicts with the target window", code: 4) } }
        if let title = titleHint, !c.title.localizedCaseInsensitiveContains(title) { try fail("Title conflicts with the target window", code: 4) }
        if let id = windowIdHint, id != Int(c.windowId) { try fail("Window ID conflicts with the target window", code: 4) }
        return c
    }
    if !noLock, let l = commandFocusLock ?? readLock() {
        if let id = windowIdHint, id != Int(l.windowId) { try fail("Window ID conflicts with locked window", code: 4) }
        if let p = commandTargetPid, p != l.pid { try fail("--pid conflicts with locked window pid \(l.pid); unlock or use --no-lock", code: 4) }
        if let hint = appHint {
            guard scopedAppHintMatches(hint, pid: l.pid) else { try fail("App target conflicts with locked window; unlock before retargeting", code: 4) }
        }
        guard kill(l.pid, 0) == 0 || errno == EPERM else { try fail("Locked app \(l.app) (pid \(l.pid)) exited; lock remains active. Explicitly unlock before selecting another target.", code: 4) }
        guard let info = cgWindowInfo(l.windowId), (info[kCGWindowOwnerPID as String] as? Int) == Int(l.pid) else {
            try fail("锁定的窗口（\(l.app)「\(l.title)」id \(l.windowId)）已经关闭。xyzlcu unlock 后重新 lock", code: 4)
        }
        if !bgCaptureOnly && (info[kCGWindowIsOnscreen as String] as? Bool) != true {
            if !unminimizeRestoreFlag {
                try fail("锁定的窗口现在不在屏幕上（最小化了，或在别的桌面空间）。后台模式截不到也点不到它。可用 --unminimize-restore 临时恢复。", code: 4)
            }
        }
        let r = cgBounds(info), t = info[kCGWindowName as String] as? String ?? l.title
        if let title = titleHint, !t.localizedCaseInsensitiveContains(title) { try fail("Title conflicts with locked window; unlock before retargeting", code: 4) }
        try guardSessionScope(bundleId: l.bundleId.isEmpty ? NSRunningApplication(processIdentifier: l.pid)?.bundleIdentifier : l.bundleId)
        let t2 = BGTarget(pid: l.pid, app: NSRunningApplication(processIdentifier: l.pid), appName: l.app, windowId: l.windowId, frame: r, title: t,
                          locked: true, exactAXWindow: l.focusSession != nil)
        bgCache = t2; return t2
    }
    guard let a = commandTargetPid.map({ "pid:\($0)" }) ?? appHint, !a.isEmpty else { try fail("后台模式需要目标窗口：先 xyzlcu lock --app App [--window-title 标题]，或给这条命令加 --app App", code: 4) }
    guard let app = findApp(a) else { try fail("找不到应用: \(a)", code: 4) }
    try guardSessionScope(bundleId: app.bundleIdentifier)
    let (wid, r, t) = try pickWindow(app, title: titleHint, id: windowIdHint)
    let t2 = BGTarget(pid: app.processIdentifier, app: app, appName: app.xName ?? a, windowId: wid, frame: r, title: t, locked: false)
    if bgAllowOffscreenAX, let w = t2.axWin, (attr(w, kAXMinimizedAttribute) as? Bool) == true, !unminimizeRestoreFlag {
        try fail("\(t2.appName) 的窗口「\(t)」已最小化到 Dock；先恢复窗口再用后台输入，或加 --unminimize-restore", code: 4)
    }
    bgCache = t2; return t2
}
func frontPid() -> pid_t { drainRunLoop(); return NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1 }
func cursorPos() -> CGPoint { let p = NSEvent.mouseLocation; return CGPoint(x: p.x, y: mainDisplayHeight() - p.y) }
/// 后台事件用私有事件源，不和真实键鼠的 HID 状态（按住的修饰键等）混在一起
let bgSource = localInputSource(.privateState)
/// 锁定模式的结果都带上：route、窗口、坐标系、真实鼠标有没有动、前台应用有没有变
func bgResult(_ t: BGTarget, route: String, front0: pid_t, cur0: CGPoint, t0: Date, _ extra: [String: Any] = [:]) -> [String: Any] {
    let cur1 = cursorPos(), f1 = frontPid()
    var o: [String: Any] = ["ok": true, "route": route, "background": true, "app": t.appName, "pid": Int(t.pid), "windowId": Int(t.windowId), "window": t.title,
                            "locked": t.locked, "coords": "window", "windowFrame": ["x": Int(t.frame.minX), "y": Int(t.frame.minY), "w": Int(t.frame.width), "h": Int(t.frame.height)],
                            "cursorMoved": abs(cur1.x - cur0.x) > 0.5 || abs(cur1.y - cur0.y) > 0.5, "frontmostChanged": f1 != front0,
                            "ms": Int(Date().timeIntervalSince(t0) * 1000)]
    if f1 != front0 { o["warning"] = "前台应用变了（\(front0) → \(f1)）：目标应用可能自己把窗口提到了前面" }
    o.merge(extra) { a, _ in a }
    return o
}
/// Live window bounds after `--unminimize-restore`; otherwise the cached target frame.
func bgLiveFrame(_ t: BGTarget) -> CGRect {
    if backgroundRestoreActive,
       let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], t.windowId) as? [[String: Any]],
       let w = list.first {
        let live = cgBounds(w)
        if live.width >= 40, live.height >= 40 { return live }
    }
    return t.frame
}
/// 窗口内相对坐标 → 全局点坐标，越界报错
func bgGlobal(_ t: BGTarget, _ x: Double, _ y: Double) throws -> CGPoint {
    try bgGlobal(in: bgLiveFrame(t), x, y)
}
func bgGlobal(in frame: CGRect, _ x: Double, _ y: Double) throws -> CGPoint {
    guard x >= 0, y >= 0, x < frame.width, y < frame.height else {
        try fail("坐标 (\(x), \(y)) 不在窗口里（锁定模式下坐标相对窗口左上角，窗口大小 \(Int(frame.width))x\(Int(frame.height))）", code: 4)
    }
    return CGPoint(x: frame.minX + x, y: frame.minY + y)
}
func axActions(_ el: AXUIElement) -> [String] {
    var names: CFArray?
    return AXUIElementCopyActionNames(el, &names) == .success ? ((names as? [String]) ?? []) : []
}
func sameWindow(_ el: AXUIElement, _ t: BGTarget) -> Bool {
    var pid: pid_t = 0
    guard AXUIElementGetPid(el, &pid) == .success, pid == t.pid else { return false }
    guard let w = t.axWin else { return false }
    var current: AXUIElement? = el
    for _ in 0..<80 {
        guard let e = current else { break }
        if CFEqual(e, w) { return true }
        if let ew = axElement(attr(e, kAXWindowAttribute)), CFEqual(ew, w) { return true }
        current = axElement(attr(e, kAXParentAttribute))
    }
    return false
}
/// 命中测试：全局点上是这个应用的哪个元素（问应用本身，窗口被挡住也能拿到）
func bgHit(_ t: BGTarget, _ g: CGPoint) throws -> AXUIElement? {
    try checkCommandDeadline()
    var hit: AXUIElement?
    if AXUIElementCopyElementAtPosition(t.axApp, Float(g.x), Float(g.y), &hit) == .success,
       let hit, sameWindow(hit, t) { return hit }
    guard let root = t.axWin else { try fail("AX hit window unavailable; search incomplete.", code: 5) }
    var queue: [(AXUIElement, Int)] = [(root, 0)], seen = Set<AXUIElement>([root])
    var best: (AXUIElement, Int, Int)?, head = 0
    while head < queue.count {
        try checkCommandDeadline()
        let (el, depth) = queue[head]; head += 1
        guard sameWindow(el, t) else { try fail("AX hit ownership unavailable; search incomplete.", code: 5) }
        if let f = frame(el), let x = f["x"], let y = f["y"], let w = f["w"], let h = f["h"],
           CGRect(x: x, y: y, width: w, height: h).contains(g) {
            let area = max(0, w * h)
            if let previous = best {
                if depth > previous.1 || (depth == previous.1 && area < previous.2) { best = (el, depth, area) }
            } else { best = (el, depth, area) }
        }
        let kids = try boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: depth < 20 ? 1200 - queue.count : 0,
                                             width: 1200, operation: "AX coordinate hit")
        for child in kids where seen.insert(child).inserted { queue.append((child, depth + 1)) }
    }
    return best?.0
}
private let fingerprintAttrs = [kAXRoleAttribute, kAXTitleAttribute, kAXValueAttribute,
                                kAXSelectedAttribute, kAXFocusedAttribute] as CFArray
/// Bounded observation sample; never use it to establish absence or authorize retry.
func bgAXFingerprint(_ t: BGTarget) -> String? {
    guard let root = t.axWin else { return nil }
    var budget = ObservationNodeBudget<AXUIElement>(limit: 120)
    _ = budget.admit(root)
    var queue = [root], values: [String] = [], head = 0
    while head < queue.count {
        guard (try? checkCommandDeadline()) != nil else { return nil }
        let el = queue[head]; head += 1
        guard let snapshot = axValues(el, fingerprintAttrs), legacyAXReadComplete(snapshot) else { return nil }
        let fields = snapshot.map { axs(clean($0)) ?? "" }
        // A bounded sample can miss changes; do not retain arbitrary-sized text.
        values.append(fields.map { String($0.prefix(1024)) }.joined(separator: "\u{1f}"))
        if budget.remaining > 0 {
            // A deliberate prefix is allowed here, but an IPC error must
            // invalidate the sample rather than imitate a state change.
            guard (try? checkCommandDeadline()) != nil else { return nil }
            var count: CFIndex = 0
            let status = AXUIElementGetAttributeValueCount(el, kAXChildrenAttribute as CFString, &count)
            if status == .attributeUnsupported || status == .noValue || status == .notImplemented { continue }
            guard status == .success, count >= 0 else { return nil }
            let take = min(count, budget.remaining)
            if take > 0 {
                guard (try? checkCommandDeadline()) != nil else { return nil }
                var raw: CFArray?
                guard AXUIElementCopyAttributeValues(el, kAXChildrenAttribute as CFString, 0, take, &raw) == .success,
                      let kids = raw as? [AXUIElement], kids.count == take else { return nil }
                for child in kids where budget.admit(child) == .admitted { queue.append(child) }
            }
        }
    }
    return values.joined(separator: "\u{1e}")
}
func bgAXVerification(_ t: BGTarget, before: String?) -> [String: Any] {
    guard let before = before else { return ["verified": false, "reason": "Target AX state is unavailable; PID event delivery has no acknowledgement"] }
    for _ in 0..<12 {
        guard (try? checkCommandDeadline()) != nil else { break }
        if let after = bgAXFingerprint(t), before != after { return ["verified": true, "verification": "target-ax-state-changed"] }
        sleepMs(10)
    }
    return ["verified": false, "reason": "No observable target AX state change; event delivery / AX success alone does not prove the intended effect"]
}
func describe(_ el: AXUIElement) -> [String: Any] {
    var o: [String: Any] = ["role": str(el, kAXRoleAttribute) ?? ""]
    if let s = str(el, kAXSubroleAttribute) { o["subrole"] = s }
    let l = label(el); if !l.isEmpty { o["title"] = short(l, 60) }
    return o
}
/// CGEventPostToPid 的鼠标事件：位置是全局点，标上目标窗口号；不移动真实鼠标
func pidMouse(_ t: BGTarget, _ g: CGPoint, right: Bool, double: Bool,
              beforeDispatch: () throws -> Void = {}) throws {
    if commandFocusLock != nil { try refuseFocusScope("该控件需要模拟鼠标事件。专注模式仅支持窗口内的辅助功能点击。") }
    let (down, up, btn): (CGEventType, CGEventType, CGMouseButton) = right ? (.rightMouseDown, .rightMouseUp, .right) : (.leftMouseDown, .leftMouseUp, .left)
    let pointer = try PIDPointerTarget(t)
    guard pointer.frame.contains(g) else { try groundingChanged() }
    try pointer.prepare(beforeDispatch: beforeDispatch)
    func ev(_ type: CGEventType, _ clicks: Int64) throws {
        if type != up { try beforeDispatch() }
        let e = CGEvent(mouseEventSource: bgSource, mouseType: type, mouseCursorPosition: g, mouseButton: btn)
        e?.setIntegerValueField(.mouseEventClickState, value: clicks)
        try pointer.send(e, release: type == up)
    }
    try ev(.mouseMoved, 0)
    try pointer.wait(max(stepDelay, hoverDelayMs))
    for count: Int64 in 1...(double ? 2 : 1) {
        if count == 2 { try pointer.wait(max(stepDelay, doubleClickGapMs)) }
        try holdPointer(wait: pointer.wait, press: { try ev(down, count) }, release: { try ev(up, count) })
    }
}
let pressableRoles: Set<String> = ["AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXMenuItem", "AXTab",
                                   "AXDisclosureTriangle", "AXSwitch", "AXToggle", "AXIncrementor", "AXCell", "AXRow", "AXImage", "AXStaticText"]
let focusableRoles: Set<String> = ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox", "AXSecureTextField"]
/// A timeout can mean that the provider handled the action before losing the reply.
/// Only an explicit unsupported response permits a different click route.
func performOptionalAXAction(_ action: String, on element: AXUIElement) throws -> Bool {
    let result = try deadlineAXPerform(element, action as CFString)
    switch AXFallbackDisposition.classify(result, operation: .action) {
    case .accepted: return true
    case .unsupported: return false
    case .uncertain: try fail("\(action) returned AXError \(result.rawValue). Check the target state before retrying.", code: 5)
    }
}

/// Providers may expose the text or image inside a control as its own AX element.
/// Use only that element and its ancestry, never a neighbour at the same coordinates.
func focusClickElement(_ element: AXUIElement, target: BGTarget, session: LockInfo,
                       right: Bool, double: Bool, mouseRequired: Bool) throws -> String {
    if double || mouseRequired { try refuseFocusScope("专注模式使用控件的辅助功能动作；该点击要求模拟鼠标。") }
    let action = right ? kAXShowMenuAction : kAXPressAction
    let wrappers = ["AXStaticText", "AXImage", "AXGroup"]
    let boundaries = ["AXWindow", "AXApplication", "AXWebArea", "AXScrollArea", "AXSplitGroup", "AXToolbar", "AXMenuBar"]
    var owner = element
    var current: AXUIElement? = element
    for _ in 0..<12 {
        guard let e = current, sameWindow(e, target), let role = str(e, kAXRoleAttribute) else { break }
        if boundaries.contains(role) {
            if CFEqual(e, element) { try refuseFocusScope("请指定窗口内的一个控件。") }
            break
        }
        if (attr(e, kAXEnabledAttribute) as? NSNumber)?.boolValue == false {
            try fail("目标控件已停用。", code: 5)
        }
        if axActions(e).contains(action) { owner = e; break }
        guard wrappers.contains(role) else { break }
        current = axElement(attr(e, kAXParentAttribute))
    }
    // Without an advertised action, some providers still accept it directly on
    // the requested element. Dispatch once, after completing the read-only search.
    try verifyFocusTarget(session)
    guard sameWindow(owner, target), sameWindow(element, target) else { try refuseFocusScope("控件已离开专注窗口。") }
    if try performOptionalAXAction(action, on: owner) {
        if right { return CFEqual(owner, element) ? "ax-showmenu" : "ax-ancestor-showmenu" }
        return CFEqual(owner, element) ? "ax-press" : "ax-ancestor-press"
    }
    try refuseFocusScope("该元素和所属控件没有提供相应的辅助功能动作。用 observe 或 find 查看窗口内可操作的控件。")
}
/// 后台点击：AX（按 / 聚焦 / 选中）→ PostToPid。返回 route 和命中的元素
/// 后台滚动：找到点下方的 AXScrollArea，直接设它滚动条的 AXValue（0…1）。很多应用（如 Safari 网页）会忽略投递给后台进程的滚轮事件
func bgAXScroll(_ t: BGTarget, _ g: CGPoint, dx: Double, dy: Double) throws -> [String: Any]? {
    guard var e = try bgHit(t, g), sameWindow(e, t) else { return nil }
    let pts = 40.0  // 1 "行" ≈ 40pt
    for _ in 0..<40 {
        if str(e, kAXRoleAttribute) == "AXScrollArea" {
            let vis = frame(e) ?? [:]
            let kids = try boundedLegacyAttribute(e, kAXChildrenAttribute, remaining: LegacyAXBudget.children,
                                                 width: LegacyAXBudget.children, operation: "AX scroll geometry").filter { str($0, kAXRoleAttribute) != "AXScrollBar" }
            let content = kids.compactMap { frame($0) }.max { ($0["w"]! * $0["h"]!) < ($1["w"]! * $1["h"]!) } ?? [:]
            var out: [String: Any] = ["scrollArea": describe(e)]
            var moved = false, verified = true
            for (axis, d, sbName, cs, vs) in [("v", dy, kAXVerticalScrollBarAttribute, content["h"] ?? 0, vis["h"] ?? 0),
                                               ("h", dx, kAXHorizontalScrollBarAttribute, content["w"] ?? 0, vis["w"] ?? 0)] where d != 0 {
                guard let sbo = attr(e, sbName), CFGetTypeID(sbo) == AXUIElementGetTypeID() else { continue }
                let sb = sbo as! AXUIElement
                guard axSettable(sb, kAXValueAttribute), let old = (attr(sb, kAXValueAttribute) as? NSNumber)?.doubleValue else { continue }
                let range = Double(cs - vs)
                let step = range > 1 ? d * pts / range : d * 0.1
                let nv = min(1, max(0, old - step))
                if try optionalDeadlineAXSet(sb, kAXValueAttribute as CFString, NSNumber(value: nv)) {
                    usleep(80_000)  // 部分应用（Safari）异步更新滚动条值
                    let after = (attr(sb, kAXValueAttribute) as? NSNumber)?.doubleValue ?? -1
                    let r3 = { (x: Double) in (x * 1000).rounded() / 1000 }
                    out[axis] = ["from": r3(old), "to": r3(nv), "readBack": r3(after)]
                    moved = true
                    verified = verified && abs(after - nv) < 0.01
                }
            }
            out["verified"] = verified && moved
            if !verified { out["reason"] = "AX scrollbar write was accepted but its value did not match on readback" }
            return moved ? out : nil
        }
        guard let p = attr(e, kAXParentAttribute), CFGetTypeID(p) == AXUIElementGetTypeID() else { return nil }
        e = p as! AXUIElement
        if !sameWindow(e, t) { return nil }
    }
    return nil
}
func bgClick(_ t: BGTarget, _ g: CGPoint, right: Bool, double: Bool, via: String,
             beforeDispatch: () throws -> Void = {}) throws -> (String, [String: Any]) {
    if commandFocusLock != nil && (double || via == "pid") { try refuseFocusScope("专注模式支持窗口内的辅助功能单击。") }
    var info: [String: Any] = ["at": ["x": Int(g.x - t.frame.minX), "y": Int(g.y - t.frame.minY)]]
    var tried: [[String: Any]] = []
    let before = bgAXFingerprint(t)
    if via == "auto" || via == "ax" {
        if double && via == "auto" { tried.append(["route": "ax", "result": "双击没有对应的 AX 动作"]) }
        else if let hit = try bgHit(t, g) {
            info["hit"] = describe(hit)
            if !sameWindow(hit, t) { try fail("这个位置上是 \(t.appName) 的另一个窗口里的元素，已拒绝（锁定的是「\(t.title)」）", code: 4) }
            let stopRoles: Set<String> = ["AXWindow", "AXApplication", "AXWebArea", "AXScrollArea", "AXSplitGroup", "AXToolbar"]
            /// 对一个元素试 AX 动作：右键 → AXShowMenu；输入框 → 聚焦；按钮类 → AXPress；行 / 单元格 → 选中
            func act(_ e: AXUIElement, first: Bool) throws -> String? {
                guard sameWindow(e, t) else { return nil }
                let role = str(e, kAXRoleAttribute) ?? ""
                let acts = axActions(e)
                if right {
                    guard acts.contains("AXShowMenu") else { return nil }
                    try beforeDispatch()
                    return try performOptionalAXAction("AXShowMenu", on: e) ? "ax-showmenu" : nil
                }
                if focusableRoles.contains(role), try focusTextElement(e, beforeDispatch: beforeDispatch) { return "ax-focus" }
                if acts.contains(kAXPressAction) && (pressableRoles.contains(role) || first) {
                    try beforeDispatch()
                    if try performOptionalAXAction(kAXPressAction, on: e) { return "ax-press" }
                    tried.append(["route": "ax-press", "role": role, "result": "Explicitly unsupported AXPress"])
                }
                if role == "AXRow" || role == "AXCell", axSettable(e, kAXSelectedAttribute) {
                    try beforeDispatch()
                    if try optionalDeadlineAXSet(e, kAXSelectedAttribute as CFString, kCFBooleanTrue) { return "ax-select" }
                }
                return nil
            }
            // 1) 命中的元素和它的上级
            var chain: [AXUIElement] = [], roles: [String] = []
            var el: AXUIElement? = hit, toolbar: AXUIElement?
            while let e = el, chain.count < 7 {
                let role = str(e, kAXRoleAttribute) ?? ""
                roles.append(role)
                if stopRoles.contains(role) { if role == "AXToolbar" { toolbar = e }; break }
                chain.append(e)
                if let r = try act(e, first: chain.count == 1) { info["element"] = describe(e); info.merge(bgAXVerification(t, before: before)) { _, b in b }; return (r, info) }
                el = axElement(attr(e, kAXParentAttribute))
            }
            // 2) 命中测试有时落在控件旁边的装饰元素上（比如 Safari 地址栏上显示网址的静态文字）：
            //    在近处父级的子树里找框住这个点的输入框 / 按钮，面积小的优先
            if !right, let root = toolbar ?? chain.dropFirst().prefix(3).last ?? chain.first {
                var found: [(AXUIElement, CGFloat)] = [], queue: [(AXUIElement, Int)] = [(root, 0)], n = 0
                var seen = Set<AXUIElement>([root])
                while n < queue.count {
                    try checkCommandDeadline()
                    let (e, d) = queue[n]; n += 1
                    guard sameWindow(e, t) else { try fail("AX nearby ownership unavailable; search incomplete.", code: 5) }
                    let role = str(e, kAXRoleAttribute) ?? ""
                    if focusableRoles.contains(role) || (pressableRoles.contains(role) && role != "AXStaticText" && role != "AXImage"),
                       !chain.contains(where: { CFEqual($0, e) }), let f = frame(e) {
                        let r = CGRect(x: f["x"]!, y: f["y"]!, width: f["w"]!, height: f["h"]!)
                        if r.contains(g) { found.append((e, r.width * r.height)) }
                    }
                    if d < 4 {
                        let kids = try boundedLegacyAttribute(e, kAXChildrenAttribute, remaining: 300 - queue.count,
                                                             width: 300, operation: "AX nearby hit")
                        for c in kids where seen.insert(c).inserted { queue.append((c, d + 1)) }
                    }
                }
                for (e, _) in found.sorted(by: { $0.1 < $1.1 }) {
                    if let r = try act(e, first: false) { info["element"] = describe(e); info["nearby"] = true; info.merge(bgAXVerification(t, before: before)) { _, b in b }; return (r, info) }
                }
            }
            tried.append(["route": "ax", "result": "命中的元素和它的上级都没有可用的 AX 动作", "chain": roles])
        } else { tried.append(["route": "ax", "result": "命中测试没有拿到元素"]) }
        if commandFocusLock != nil { try refuseFocusScope("该位置没有可用的辅助功能动作。用 find 查找窗口内的控件。\(jsonText(tried))") }
        if via == "ax" { try fail("AX 点不了这个位置：\(jsonText(tried))。可用 --via pid", code: 4) }
    }
    if via == "auto" || via == "pid" {
        try pidMouse(t, g, right: right, double: double, beforeDispatch: beforeDispatch)
        info["tried"] = tried
        info.merge(bgAXVerification(t, before: before)) { _, b in b }
        info["note"] = "鼠标事件已直接投递给应用进程（没有移动真实鼠标）；应用在后台时有的应用会忽略这种事件，请截图核对"
        return ("pid-mouse", info)
    }
    try fail("--via 只能是 auto、ax、pid（后台模式）", code: 1)
}
/// 后台按键 / 输入前：锁定窗口必须是应用的主 / 焦点窗口，否则按键会进应用的别的窗口。会尝试（不激活应用地）把它设成主窗口
func bgEnsureKeyWindow(_ t: BGTarget, beforeDispatch: () throws -> Void = {}) throws {
    if let expected = commandFocusLock { try verifyFocusTarget(expected) }
    guard let w = t.axWin else { try fail("对不上锁定窗口的辅助功能元素，为了不把按键打进别的窗口，已拒绝", code: 4) }
    func isMain() -> Bool {
        if let f = axElement(attr(t.axApp, kAXFocusedWindowAttribute)) { return CFEqual(f, w) }
        if let m = axElement(attr(t.axApp, kAXMainWindowAttribute)) { return CFEqual(m, w) }
        return false
    }
    if isMain() { return }
    if commandFocusLock != nil && !backgroundRestoreActive { try refuseFocusScope("目标应用的键盘焦点已转至其他窗口，已停止本次操作。") }
    try beforeDispatch()
    _ = try optionalDeadlineAXSet(w, kAXMainAttribute as CFString, kCFBooleanTrue)
    try beforeDispatch()
    _ = try optionalDeadlineAXSet(w, kAXFocusedAttribute as CFString, kCFBooleanTrue)
    for _ in 0..<20 where !isMain() { sleepMs(10) }
    if !isMain() { try fail("锁定的窗口「\(t.title)」不是 \(t.appName) 的焦点窗口，设不过去；按键会进别的窗口，已拒绝", code: 4) }
}
/// 后台 type 最近一次实际写入的输入框位置（全局点坐标），给小键盘分身定位用
var bgTypeAnchorFrame: CGRect? = nil
func bgElementRect(_ el: AXUIElement) -> CGRect? {
    guard let f = frame(el), let w = f["w"], let h = f["h"], w > 0, h > 0 else { return nil }
    return CGRect(x: f["x"] ?? 0, y: f["y"] ?? 0, width: w, height: h)
}
func bgElementEditable(_ el: AXUIElement) -> Bool {
    let role = str(el, kAXRoleAttribute)
    let enabled = (attr(el, kAXEnabledAttribute) as? Bool) ?? true
    return BackgroundTypeTargetPolicy.focusedIsEditable(role: role, enabled: enabled,
        valueSettable: axSettable(el, kAXValueAttribute), selectedTextSettable: axSettable(el, kAXSelectedTextAttribute))
}
/// 在后台目标窗口里找可输入的文本框：AXTextArea / AXTextField / AXComboBox / AXSearchField（含网页里的可编辑区）
func bgFindEditableText(_ t: BGTarget) throws -> (AXUIElement, String)? {
    guard let win = t.axWin else { return nil }
    var queue: [(AXUIElement, Int)] = [(win, 0)], head = 0, visited = 0
    var seen = Set<AXUIElement>()
    var els: [AXUIElement] = [], cands: [BackgroundTypeTargetPolicy.Candidate] = []
    while head < queue.count, visited < BackgroundTypeTargetPolicy.maxVisitedNodes {
        try checkCommandDeadline()
        let (el, depth) = queue[head]; head += 1
        guard seen.insert(el).inserted else { continue }
        visited += 1
        let role = str(el, kAXRoleAttribute) ?? ""
        if BackgroundTypeTargetPolicy.isStandardTextRole(role), sameWindow(el, t) {
            let r = bgElementRect(el) ?? .zero
            let labelText = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", "AXIdentifier"]
                .compactMap { str(el, $0) }.joined(separator: " ")
            els.append(el)
            cands.append(.init(role: role, enabled: (attr(el, kAXEnabledAttribute) as? Bool) ?? true,
                               focused: (attr(el, kAXFocusedAttribute) as? Bool) ?? false,
                               settable: axSettable(el, kAXValueAttribute) || axSettable(el, kAXSelectedTextAttribute),
                               width: Double(r.width), height: Double(r.height), label: labelText))
            if els.count >= BackgroundTypeTargetPolicy.maxCandidates { break }
        }
        if depth < 60 { for c in children(el) { queue.append((c, depth + 1)) } }
    }
    guard let i = BackgroundTypeTargetPolicy.bestCandidate(cands) else { return nil }
    return (els[i], "fallback-scan")
}
/// 后台 type 的输入框：--ref > --role/--title/--id > 应用焦点元素（必须可输入）> 窗口里自动找到的输入框
func bgTypeTargetElement(_ t: BGTarget, role: String?, subrole: String?, title: String?, ref: String?, index: Int, contains: Bool) throws -> (AXUIElement, String) {
    if ref != nil || role != nil || subrole != nil || title != nil {
        let (el, _) = try inputTarget("pid:\(t.pid)", role: role, subrole: subrole, title: title, window: nil, index: index, contains: contains, ref: ref)
        guard sameWindow(el, t) else { try fail("Text target is outside the locked window", code: 4) }
        return (el, ref != nil ? "ref" : "selector")
    }
    let focused = axElement(attr(t.axApp, kAXFocusedUIElementAttribute))
    if let f = focused, sameWindow(f, t), bgElementEditable(f) { return (f, "focused") }
    // 焦点可能落在输入框里面的子元素上：向上找最近的文本框
    if let f = focused, sameWindow(f, t) {
        var cur = axElement(attr(f, kAXParentAttribute))
        for _ in 0..<6 {
            guard let c = cur else { break }
            if bgElementEditable(c), BackgroundTypeTargetPolicy.isStandardTextRole(str(c, kAXRoleAttribute)) { return (c, "focused-ancestor") }
            cur = axElement(attr(c, kAXParentAttribute))
        }
    }
    if let (el, how) = try bgFindEditableText(t) { return (el, how) }
    let roleName = focused.flatMap { str($0, kAXRoleAttribute) } ?? "无"
    try fail("没有焦点输入框（当前焦点元素：\(roleName)），窗口里也没找到可输入的文本框；用 --role/--title 或 --ref 指定输入框", code: 4)
}
func bgType(_ t: BGTarget, _ text0: String, via: String, role: String? = nil, subrole: String? = nil, title: String? = nil,
            ref: String? = nil, index: Int = 1, contains: Bool = false,
            mode: BackgroundTypeTargetPolicy.Mode = .insert) throws -> (String, [String: Any]) {
    guard ["auto", "ax", "pid", "paste", "events", "hid"].contains(via) else { try fail("后台模式下 --via 只能是 auto、ax、pid、paste、events、hid") }
    // Refuse forbidden routes before changing AX focus or reading the pasteboard.
    if via == "events" || via == "hid" { try guardGlobalInput(targetPid: t.pid) }
    if via == "paste" { try guardPasteScope() }
    if via == "paste" && inputPolicy.strict && !inputPolicy.permitsGlobal { try refuseGlobal("Shared pasteboard requires --allow-global in locked mode") }
    try bgEnsureKeyWindow(t)
    let (el, targetSource) = try bgTypeTargetElement(t, role: role, subrole: subrole, title: title, ref: ref, index: index, contains: contains)
    bgTypeAnchorFrame = bgElementRect(el)
    var info: [String: Any] = ["element": describe(el), "targetSource": targetSource, "mode": mode.rawValue]
    if let r = bgTypeAnchorFrame { info["elementFrame"] = ["x": Int(r.minX), "y": Int(r.minY), "w": Int(r.width), "h": Int(r.height)] }
    var replaceAll = mode == .replace
    if via == "events" || via == "hid" {
        let before = axStringValue(el)
        keyTargetPid = nil; try typeText(text0)
        let verified = waitValueChange(el, from: before, contains: text0, ms: 600) == true
        info["verified"] = verified
        if !verified { info["reason"] = "HID was explicitly permitted but no matching AX text change was observed" }
        return ("events-hid", info)
    }
    // --append：整体写成「原内容 + 新文字」，不依赖光标位置（应用聚焦时可能把光标放到开头）
    var text = text0
    if mode == .append, let v = axStringValue(el) {
        text = v + text0; replaceAll = true
        info["mode"] = "append"
    }
    let result = try writeText("pid:\(t.pid)", el, text, replaceAll: replaceAll, via: via)
    info.merge(result) { _, b in b }
    if let v = axStringValue(el) { info["valueAfter"] = String(v.prefix(500)) }
    return (result["route"] as? String ?? "pid-keys", info)
}

/// Unicode typing only uses the public process-local CGEvent API. No HID fallback,
/// no shared pasteboard, and no private SLEvent / legacy Carbon PSN route.
func typeTextBG(_ text: String, target: BGTarget, field: AXUIElement? = nil) throws {
    try KeyboardRecipient(background: target, field: field).type(text)
}
func bgKeys(_ t: BGTarget, _ combos: [String], via: String) throws -> (String, [[String: Any]]) {
    guard ["auto", "pid", "menu"].contains(via) else { try fail("后台模式下 --via 只能是 auto、pid、menu") }
    for c in combos where via == "menu" || ((inputPolicy.strict || via == "auto") && menuCommandModifier(c)) {
        try validateMenuCombination(c)
    }
    // Preflight the entire sequence so a later unsafe combo cannot partially apply it.
    for c in combos { let (_, flags, key) = try parseCombo(c); try guardScopedKey(key: key, flags: flags) }
    let recipient = try KeyboardRecipient(background: t)
    try bgEnsureKeyWindow(t, beforeDispatch: guardOngoingAgentMutation)
    var res: [[String: Any]] = []
    var route = via == "menu" ? "ax-menu" : "pid-keys"
    for (i, c) in combos.enumerated() {
        if i > 0 { try waitForTask(stepDelay) }
        try guardOngoingAgentMutation()
        try bgEnsureKeyWindow(t, beforeDispatch: guardOngoingAgentMutation)
        if let focused = axElement(attr(t.axApp, kAXFocusedUIElementAttribute)), !sameWindow(focused, t) {
            try fail("Focused element is outside the locked window; refusing PID keys", code: 4)
        }
        let (k, f, name) = try parseCombo(c)
        let before = bgAXFingerprint(t)
        let autoMenu = commandFocusLock == nil && via == "auto" && f.contains(.maskCommand)
        let shouldResolve = via == "menu" || autoMenu || (inputPolicy.strict && f.contains(.maskCommand))
        let shortcut = shouldResolve ? try menuItemForShortcut(t.axApp, keyName: name, keycode: k, flags: f, app: t.app) : nil
        if let shortcut, !scopedShortcutMenuAllowed(shortcut.path) {
            try fail("refused: resolved shortcut menu is not confined to the target document", code: 6)
        }
        if let shortcut, autoMenu || via == "menu" {
            var result = try shortcut.press(background: t)
            result["key"] = c
            result["route"] = "ax-menu"
            res.append(result)
        } else if via == "auto", let (btn, which) = dialogButtonFor(t, name: name, flags: f), sameWindow(btn, t), case let bl = label(btn),
                  try performOptionalAXAction(kAXPressAction, on: btn) {
            res.append(["key": c, "route": "ax-press-\(which)", "button": bl])
        } else if via == "menu" {
            try fail("\(t.appName) 的菜单里没有快捷键为 \(c) 的菜单项", code: 4)
        } else {
            // Recheck the pinned window after potentially slow menu inspection.
            try recipient.pair(k, flags: f)
            res.append(["key": c, "route": "pid-keys"])
        }
        res[res.count - 1].merge(bgAXVerification(t, before: before)) { _, b in b }
        route = res.last?["route"] as? String ?? route
    }
    return (route, res)
}
/// 锁定窗口（或它上面的表单 / sheet）里 Esc / Return 对应的取消 / 默认按钮
func dialogButtonFor(_ t: BGTarget, name: String, flags: CGEventFlags) -> (AXUIElement, String)? {
    guard let w = t.axWin, flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty else { return nil }
    let n = name.lowercased()
    let attrName: String, which: String
    if ["escape", "esc"].contains(n) { attrName = kAXCancelButtonAttribute; which = "cancel" }
    else if ["return", "enter"].contains(n) {
        // 多行文本里的回车是换行，不当成按默认按钮
        if let fe = axElement(attr(t.axApp, kAXFocusedUIElementAttribute)), str(fe, kAXRoleAttribute) == "AXTextArea" { return nil }
        attrName = kAXDefaultButtonAttribute; which = "default"
    } else { return nil }
    let sheets = children(w).filter { str($0, kAXRoleAttribute) == "AXSheet" }
    for host in sheets.reversed() + [w] {
        if let b = attr(host, attrName), CFGetTypeID(b) == AXUIElementGetTypeID() {
            let be = b as! AXUIElement
            if (attr(be, kAXEnabledAttribute) as? Bool) != false { return (be, which) }
        }
    }
    // 别的进程托管的面板（打开 / 存储）不提供 AXCancelButton：按标题找「取消」按钮
    if which == "cancel" {
        let titles: Set<String> = ["取消", "Cancel", "取消", "Annuler", "Abbrechen", "キャンセル", "취소", "Cancelar", "Annulla"]
        var q: [(AXUIElement, Int)] = (sheets.reversed() + [w]).map { ($0, 0) }; var seen = 0
        while !q.isEmpty && seen < 500 {
            let (e, d) = q.removeFirst(); seen += 1
            if str(e, kAXRoleAttribute) == "AXButton", let tt = str(e, kAXTitleAttribute), titles.contains(tt),
               (attr(e, kAXEnabledAttribute) as? Bool) != false { return (e, which) }
            if d < 8 { q += children(e).map { ($0, d + 1) } }
        }
    }
    return nil
}
/// 后台模式下拒绝会动真实鼠标 / 激活应用的命令（--allow-foreground 才放行）
func bgRefuse(_ what: String) throws {
    if inputPolicy.permitsForeground { return }
    try refuseGlobal("\(what) requires app activation, pointer movement, or app-wide state. Use --allow-foreground explicitly for this command, or create an --unsafe lock.")
}
/// --allow-foreground：把目标应用 / 窗口提到前面，再走原来的 HID 路线
func bgForeground(_ t: BGTarget) throws {
    try guardActivation(t.app)
    if let w = t.axWin { _ = try performOptionalAXAction(kAXRaiseAction, on: w) }
    try guardActivation(t.app)
    t.app?.activate(options: [])
    for _ in 0..<20 where frontPid() != t.pid { RunLoop.current.run(until: Date().addingTimeInterval(0.03)) }
}
// MARK: - 文件选择面板：由另一个进程（com.apple.appkit.xpc.openAndSavePanelService）托管的打开 / 存储面板
/// 应用当前有没有一个别的进程托管的面板（打开 / 存储），有的话返回面板进程
func remotePanel(for app: NSRunningApplication) -> (pid: pid_t, name: String, windowId: Int)? {
    let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
    let apid = app.processIdentifier
    for w in list {
        guard let op = w[kCGWindowOwnerPID as String] as? Int, op != Int(apid), (w[kCGWindowLayer as String] as? Int ?? 0) == 0 else { continue }
        let p = pid_t(op)
        let path = pathOf(p)
        let bid = NSRunningApplication(processIdentifier: p)?.bundleIdentifier ?? ""
        let isPanelSvc = bid.contains("openAndSavePanelService") || path.contains("openAndSavePanelService") || path.contains("OpenAndSavePanelService")
        guard isPanelSvc else { continue }
        // 面板服务是给某个应用开的：负责进程是它，或者窗口叠在这个应用的窗口正上方
        if responsiblePid(p) == apid || hostOfPanel(list, w) == Int(apid) {
            return (p, w[kCGWindowOwnerName as String] as? String ?? "Open and Save Panel Service", w[kCGWindowNumber as String] as? Int ?? 0)
        }
    }
    return nil
}
/// 面板窗口下面紧挨着、和它重叠的普通窗口属于哪个进程
func hostOfPanel(_ list: [[String: Any]], _ panel: [String: Any]) -> Int? {
    guard let i = list.firstIndex(where: { ($0[kCGWindowNumber as String] as? Int) == (panel[kCGWindowNumber as String] as? Int) }) else { return nil }
    let r = cgBounds(panel)
    for w in list[(i + 1)...] where (w[kCGWindowLayer as String] as? Int ?? 0) == 0 && cgBounds(w).intersects(r) {
        return w[kCGWindowOwnerPID as String] as? Int
    }
    return nil
}

// MARK: - Permission-free selftest
func runSelftest() throws {
    let savedArgs = args, savedPolicy = inputPolicy
    let savedBefore = inputFrontmostBefore, savedPointer = inputPointerBefore
    defer { args = savedArgs; inputPolicy = savedPolicy; inputFrontmostBefore = savedBefore; inputPointerBefore = savedPointer; forceProbe = false }
    var checks = 0
    func check(_ ok: Bool, _ name: String) throws {
        guard ok else { try fail("selftest failed: \(name)") }; checks += 1
    }
    // Inject both TCC calls: cover denied and already-granted states without
    // ever changing system permissions or displaying a dialog.
    var requested: [MacPermission] = []
    let recorder: (MacPermission) -> Bool = { requested.append($0); return false }
    let passive = permissionRequestReport(nil, preflight: { _ in false }, request: recorder)
    try check(requested.isEmpty && (passive["requestCommands"] as? [String: String])?.count == 3,
              "unnamed permission request is passive")
    for permission in MacPermission.allCases {
        requested.removeAll()
        for authorized in [false, true] {
            var inspected: [MacPermission] = []
            let scoped = permissionRequestReport(nil, checking: [permission], preflight: {
                inspected.append($0)
                return authorized
            }, request: recorder)
            let otherFields = MacPermission.allCases.filter { $0 != permission }.map(\.field)
            try check(inspected == [permission] && requested.isEmpty &&
                      scoped[permission.field] as? Bool == authorized && otherFields.allSatisfy { scoped[$0] == nil },
                      "scoped \(permission.rawValue) inspection reads only the selected permission")
        }
        let denied = permissionRequestReport(permission, preflight: { _ in false }, request: recorder)
        try check(requested == [permission] && denied["requestedPermissions"] as? [String] == [permission.rawValue],
                  "request selects only \(permission.rawValue)")
        requested.removeAll()
        let granted = permissionRequestReport(permission, preflight: { $0 == permission }, request: recorder)
        try check(requested.isEmpty && granted[permission.field] as? Bool == true,
                  "already granted \(permission.rawValue) skips the prompt")
        for authorized in [false, true] {
            let background = permissionRequestReport(nil, checking: [permission], backgroundHost: "Test Host",
                                                    preflight: { _ in authorized }, request: recorder)
            let guidance = (background["settingsGuidance"] as? [String: String])?[permission.rawValue]
            try check(requested.isEmpty && (background["requestCommands"] as? [String: String])?.isEmpty == true &&
                      (authorized ? guidance == nil :
                          guidance?.contains("Test Host") == true && guidance?.contains("check --permission \(permission.rawValue)") == true &&
                          guidance?.contains("MCP") == true && guidance?.contains("xyzlcu request") == false),
                      "background \(permission.rawValue) recovery checks the same host without requesting access")
        }
    }
    args = ["App", "--role", "AXTextField", "--contains", "--", "--allow-global", "--pid"]
    try check(option("--role") == "AXTextField", "option before delimiter")
    try check(flag("--contains"), "flag parsing")
    try check(!flag("--allow-global") && option("--pid") == nil, "literal options after delimiter")
    try rejectUnknownOptions("selftest")
    try check(args == ["App", "--allow-global", "--pid"], "delimiter preservation")
    args = ["--pid"]
    try check(option("--pid") == nil, "missing option value")
    args = ["App", "--unknown", "--", "literal"]
    var rejected = false
    do { try rejectUnknownOptions("selftest") } catch { rejected = true }
    try check(rejected, "unknown options rejected before delimiter")
    try check(candidateMatches(role: "AXRadioButton", wantedRole: "axradiobutton", texts: ["", "My Models (4)"], title: "models", contains: true), "description substring with role")
    try check(!candidateMatches(role: "AXButton", wantedRole: "AXRadioButton", texts: ["Models"], title: "Models", contains: true), "wrong role rejected")
    try check(!candidateMatches(role: "AXButton", wantedRole: nil, texts: ["Save As"], title: "Save", contains: false), "exact matching remains exact")
    try check(candidateMatches(role: "AXDisclosureTriangle", wantedRole: nil, texts: ["Documents"], title: "documents", contains: true), "child text matching")
    var testPoint = CGPoint(x: -12.5, y: 20.5), testSize = CGSize(width: 100, height: 42)
    let position = AXValueCreate(.cgPoint, &testPoint), size = AXValueCreate(.cgSize, &testSize)
    try check(axFrame(position, size) == ["x": -12, "y": 20, "w": 100, "h": 42], "bulk AX frame keeps point units and rounding")
    try check(axFrame(size, position) == nil && axFrame(nil, size) == nil, "invalid AX frame attributes have no coordinates")
    try check(globalInputRefusal(background: true, allow: false, target: 42, front: 42, expected: nil) != nil, "background HID denied")
    try check(globalInputRefusal(background: true, allow: true, target: 42, front: 42, expected: nil) == nil, "explicit background HID allowed with target front")
    try check(globalInputRefusal(background: true, allow: true, target: 42, front: 7, expected: nil) != nil, "allow does not override wrong target")
    try check(globalInputRefusal(background: false, allow: false, target: 42, front: 7, expected: nil) != nil, "foreground wrong target denied")
    try check(globalInputRefusal(background: false, allow: false, target: nil, front: 7, expected: 42) != nil, "expect-front guard")
    try check(globalInputRefusal(background: false, allow: false, target: nil, front: 7, expected: nil) != nil, "unscoped foreground input refused")
    try check(globalInputRefusal(background: false, allow: true, target: nil, front: 7, expected: nil) == nil, "explicit unlocked opt-in")
    try check(globalInputRefusal(background: false, allow: false, target: 42, front: 42, expected: nil) == nil, "verified named front target")
    let sequenceFronts: [pid_t] = [42, 42, 7, 42]
    var acceptedBatches = 0
    for front in sequenceFronts {
        if globalInputRefusal(background: false, allow: false, target: 42, front: front, expected: nil) != nil { break }
        acceptedBatches += 1
    }
    try check(acceptedBatches == 2, "focus change stops sequence before next batch")
    let allowedPointerScope = SessionScopePolicy.Scope(allowedBundleIds: ["example.permitted"])
    var ownerLookups = 0
    try guardPointerScope(.zero, scope: .init()) { _ in ownerLookups += 1; return nil }
    try check(ownerLookups == 0, "unrestricted pointer creates no AX owner request")
    try guardPointerScope(.zero, scope: allowedPointerScope) { _ in "example.permitted" }
    for owner in [nil, "", "example.covering"] as [String?] {
        var blocked = false
        do { try guardPointerScope(.zero, scope: allowedPointerScope) { _ in owner } }
        catch let error as XErr {
            let expected = owner == "example.covering" ? "SESSION_SCOPE_APP_DENIED" : "POINTER_OWNER_UNVERIFIED"
            blocked = error.code == 6 && error.policyCode == expected
        }
        try check(blocked, "cannot hit a covering app or unknown owner under a restricted scope")
    }
    try guardPointerFree { _, _ in false }
    for state: CGEventSourceStateID in [.hidSystemState, .combinedSessionState] {
        for button: CGMouseButton in [.left, .right, .center] {
            var refused = false
            do { try guardPointerFree { $0 == state && $1 == button } }
            catch let e as XErr where e.policyCode == "POINTER_IN_USE" { refused = true }
            try check(refused, "held button prevents shared pointer takeover")
        }
    }
    try guardPointerFree(excluding: [CGMouseButton.left.rawValue]) { _, button in button == .left }
    var samples = 0
    let inactive = SharedWaitActivity(active: false) { _ in samples += 1; return 0 }
    try check(inactive == nil && samples == 0, "no input sampling without a shared move")
    let waiting = SharedWaitActivity(active: true) { _ in UInt32.max }
    try waiting?.check { _ in UInt32.max }
    for event: CGEventType in [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel] {
        var refused = false
        do { try waiting?.check { $0 == event ? 0 : UInt32.max } }
        catch let e as XErr where e.policyCode == "INPUT_DURING_WAIT" && e.code == 6 { refused = true }
        try check(refused, "changed input count stops a shared wait, including counter wrap")
    }
    var otherButtonRefused = false
    do { try guardPointerFree(excluding: [CGMouseButton.left.rawValue]) { _, button in button == .right } }
    catch let e as XErr where e.policyCode == "POINTER_IN_USE" { otherButtonRefused = true }
    try check(otherButtonRefused, "a replay-owned left press does not authorize a held right button")
    var checkedEventSources = [String](), unavailableEventSources = [String]()
    for (name, candidate) in [("hid", eventSource), ("private", bgSource)] {
        guard let source = candidate else {
            unavailableEventSources.append(name)
            continue
        }
        let required: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents]
        try check(source.localEventsSuppressionInterval == 0 &&
                  source.getLocalEventsFilterDuringSuppressionState(.eventSuppressionStateSuppressionInterval).isSuperset(of: required) &&
                  source.getLocalEventsFilterDuringSuppressionState(.eventSuppressionStateRemoteMouseDrag).isSuperset(of: required),
                  "event source permits hardware input")
        checkedEventSources.append(name)
    }
    let displays = [CGRect(x: -300, y: -100, width: 300, height: 100), CGRect(x: 0, y: 0, width: 300, height: 300)]
    let negative = try pointerPosition(x: -30, y: -12, displays: displays)
    try check(negative == CGPoint(x: -30, y: -12), "negative display coordinates")
    for point in [CGPoint(x: 0, y: -10), CGPoint(x: 300, y: 0), CGPoint(x: CGFloat.infinity, y: 0)] {
        var refused = false
        do { _ = try pointerPosition(x: point.x, y: point.y, displays: displays) }
        catch let e as XErr where e.policyCode == "POINTER_OUT_OF_BOUNDS" { refused = true }
        try check(refused, "display gaps, edges and invalid positions refused")
    }
    for raw in ["nan", "inf", "-1", "120001", "1e90"] {
        var refused = false
        do { _ = try validatedStepDelay(raw) }
        catch let e as XErr where e.policyCode == "ARGUMENT_ERROR" { refused = true }
        try check(refused, "unsafe event delay refused")
    }
    try check(insertedTextValue("A😀B", "文", location: 1, length: 2) == "A文B", "UTF16 selection replacement")
    try check(insertedTextValue("abc", "X", location: 1, length: 0) == "aXbc", "insertion preserves surrounding text")
    try check(insertedTextValue("abc", "X", location: 8, length: 0) == nil, "invalid selection denied")
    try check(parseScript("type 'hello world'; key cmd+s") == [["type", "hello world"], ["key", "cmd+s"]], "batch quoting")
    try check(versionLess("0.6.1", "0.7.0") && !versionLess("0.7.0", "0.6.1"), "protocol version comparison")
    var probeArgumentRejected = false
    do { try execute(["check", "--probe", "--selftest-invalid-option"]) } catch { probeArgumentRejected = true }
    try check(probeArgumentRejected && !forceProbe, "failed check cannot leak HID probe state")
    let beforeScreenshotChecks = checks
    let denial = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
    let wrapper = NSError(domain: "test", code: 1, userInfo: [NSUnderlyingErrorKey: denial])
    try check(isWindowCaptureDenial(denial) && isWindowCaptureDenial(wrapper), "typed direct and wrapped SCK denial")
    try check(!isWindowCaptureDenial(NSError(domain: "test", code: denial.code)) &&
              !isWindowCaptureDenial(NSError(domain: SCStreamErrorDomain, code: 1)), "other capture failures are not denial")
    let untested = try windowCaptureReport(preflight: true, probe: false, previousDenial: false)
    let blocked = try windowCaptureReport(preflight: true, probe: false, previousDenial: true)
    let unavailable = try windowCaptureReport(preflight: false, probe: false, previousDenial: false)
    try check(untested["verified"] as? Bool == false && untested["status"] as? String == "notTested", "preflight is not a frame")
    try check(blocked["status"] as? String == "previouslyDenied" && blocked["attempted"] as? Bool == false,
              "previous capture denial survives positive preflight")
    try check(unavailable["status"] as? String == "preflightDenied", "preflight refusal is distinct")
    let stalled = SCKCaptureRequest(timeout: 0)
    var lateCallback: ((Int?, Error?) -> Void)?
    let missing: Int? = stalled.receive("test timeout") { lateCallback = $0 }
    try check(missing == nil && stalled.timedOut && stalled.errorMessage == "test timeout",
              "screenshot records a missing framework completion")
    var retried = false
    let skipped: Int? = stalled.receive("unexpected retry") { completion in retried = true; completion(1, nil) }
    try check(skipped == nil && !retried, "timed-out screenshot avoids another framework attempt")
    let next = SCKCaptureRequest(timeout: 0)
    let recovered: Int? = next.receive("unexpected timeout") { $0(42, nil) }
    lateCallback?(nil, NSError(domain: "late completion", code: 1))
    try check(recovered == 42 && !next.timedOut && next.errorMessage == nil && stalled.errorMessage == "test timeout",
              "next screenshot recovers and ignores the expired request's late error")
    // Synthetic CG metadata only: no window server query, app launch or capture.
    func fixture(_ id: Int, pid: Int = 42, title: String = "XYZStudio", width: Double = 1320,
                 height: Double = 860, layer: Int = 0, onscreen: Bool = true, alpha: Double = 1) -> [String: Any] {
        [kCGWindowNumber as String: id, kCGWindowOwnerPID as String: pid,
         kCGWindowName as String: title, kCGWindowLayer as String: layer,
         kCGWindowIsOnscreen as String: onscreen, kCGWindowAlpha as String: alpha,
         kCGWindowBounds as String: ["X": 0.0, "Y": 0.0, "Width": width, "Height": height]]
    }
    let windowFixtures = [fixture(1, pid: 99, width: 1, height: 1), fixture(2, onscreen: false),
                          fixture(3, alpha: 0), fixture(4, layer: 5), fixture(5, title: "", width: 2000),
                          fixture(6, width: 300), fixture(2586), fixture(7, pid: 77)]
    let owners = captureOwnerRanks([fixture(10, pid: 99, width: 100), fixture(2586), fixture(11, pid: 88, width: 1)])
    try check(owners[42] == 0 && owners[99] == 1 && owners[88] == nil, "screenshot app owner preferred over same-named helper")
    let ranked = rankedCaptureWindows(windowFixtures, pid: 42)
    try check(ranked.compactMap { $0[kCGWindowNumber as String] as? Int } == [2586, 6, 5], "screenshot helper filtering and ranking")
    try check(rankedCaptureWindows(windowFixtures, pid: 99).isEmpty, "screenshot helper process has no usable windows")
    try check(rankedCaptureWindows(windowFixtures, pid: 42, title: "studio").count == 2, "screenshot title filtering")
    try check(rankedCaptureWindows([fixture(9), fixture(8)]).first?[kCGWindowNumber as String] as? Int == 8, "screenshot deterministic ranking")
    try check(!screenshotSelectorConflicts(explicitWindow: false, ownerPid: nil, targetPid: 42), "screenshot pid alone has no selector conflict")
    try check(!screenshotSelectorConflicts(explicitWindow: true, ownerPid: 42, targetPid: 42), "screenshot matching owner accepted")
    try check(screenshotSelectorConflicts(explicitWindow: true, ownerPid: 7, targetPid: 42), "screenshot mismatching owner rejected")
    try check(screenshotSelectorConflicts(explicitWindow: true, ownerPid: nil, targetPid: 42), "screenshot missing explicit owner rejected")
    try check(!screenshotSelectorConflicts(explicitWindow: true, ownerPid: 42, targetPid: nil), "screenshot window alone has no pid conflict")
    let screenshotChecks = checks - beforeScreenshotChecks
    let tools = mcpTools(), names = tools.compactMap { $0["name"] as? String }
    try check(["set_text", "press", "select_popup_item", "scroll_to", "wait_text", "observe", "act", "dry_run", "guide", "locate", "locate_click", "run_plan", "stroke"].allSatisfy { names.contains($0) }, "new MCP tools exposed")
    try check(Set(names).count == names.count, "MCP names unique")
    inputPolicy = InputPolicy(background: true)
    try check(inputPolicy.strict && !inputPolicy.permitsGlobal && !inputPolicy.permitsForeground, "strict background defaults")
    inputPolicy.allowGlobal = true
    try check(inputPolicy.permitsGlobal && !inputPolicy.permitsForeground, "global override does not allow activation")
    inputPolicy.allowGlobal = false; inputPolicy.allowForeground = true
    try check(inputPolicy.permitsGlobal && inputPolicy.permitsForeground, "foreground override is explicit")
    inputPolicy = InputPolicy(background: true, unsafeLock: true)
    try check(!inputPolicy.strict && inputPolicy.permitsGlobal, "unsafe lock relaxation")
    inputPolicy = InputPolicy(background: true)
    try guardScopedMenu([["Edit", "编辑"], ["Select All", "全选"]])
    checks += 1
    for path in [[["Edit", "File"], ["Select All", "Quit"]], [["Edit"], ["Select All", "Copy"]], [["File"], ["New"]]] {
        var denied = false
        do { try guardScopedMenu(path) } catch { denied = true }
        try check(denied, "unsafe menu alternative denied")
    }
    for key in ["q", "n", "o", "c", "x", "v"] {
        var denied = false
        do { try guardScopedKey(key: key, flags: .maskCommand) } catch { denied = true }
        try check(denied, "app-wide/clipboard shortcut denied: \(key)")
    }
    try guardScopedKey(key: "a", flags: .maskCommand); checks += 1
    try check(scopedShortcutMenuAllowed("Edit>Select All") && scopedShortcutMenuAllowed("Edit>Undo Typing"), "document shortcut menus")
    try check(!scopedShortcutMenuAllowed("File>Quit") && !scopedShortcutMenuAllowed("Edit>Copy"), "resolved shortcut menu scope")
    let still = CGPoint(x: -100.25, y: 30.5)
    try check(!contentionDetected(beforePid: 1, afterPid: 1, before: still, after: still), "unchanged input context")
    try check(contentionDetected(beforePid: 1, afterPid: 2, before: still, after: still), "frontmost contention")
    try check(contentionDetected(beforePid: 1, afterPid: 1, before: still, after: CGPoint(x: -100, y: 30.5)), "fractional pointer contention")
    // Session-bound commands deliberately do not expose the legacy foreground
    // or global-input overrides. Verify their exact schemas rather than adding
    // those overrides merely to satisfy the generic tool assertion.
    let scopedSchemas: [String: Set<String>] = [
        "focus_status": [],
        "focus": ["action", "app", "pid", "window_id", "no_border", "lane"],
        "worker_status": ["task_id"],
        "file_panel": ["location", "filename", "select_path", "row_select_path", "open_path", "expand_path", "confirm_path", "cancel", "assert_no_contention"],
        "range_control": ["range_id", "expected_value", "set_value"],
        "web_choice": ["group", "item", "before_title", "after_title"],
        "table_rows": ["table_id", "row_offset", "row_limit", "select_index", "expected_cell", "scroll_fraction"],
        "act": ["ref", "action", "text", "observe", "expected_title", "wait_for", "timeout_ms", "stable_ms", "min_texts"],
        "verify_text": ["ref", "expected"],
        "dry_run": ["ref", "action", "label"],
        "guide": ["ref", "label", "circle"]
    ]
    try check(Set(scopedSchemas.keys).isSubset(of: Set(names)), "MCP scoped tools exposed")
    for tool in tools {
        let name = tool["name"] as? String ?? ""
        let schema = tool["inputSchema"] as? [String: Any] ?? [:]
        let props = schema["properties"] as? [String: Any] ?? [:]
        if let expected = scopedSchemas[name] {
            let annotations = tool["annotations"] as? [String: Bool] ?? [:]
            let readOnly = ["focus_status", "worker_status", "dry_run", "guide", "verify_text"].contains(name)
            try check(Set(props.keys) == expected &&
                      schema["additionalProperties"] as? Bool == false &&
                      annotations["readOnlyHint"] == readOnly &&
                      annotations["destructiveHint"] == !readOnly,
                      "MCP exact scoped schema: \(name)")
        } else {
            try check(props["assert_no_contention"] != nil && props["allow_foreground"] != nil,
                      "MCP contention/foreground policy exposed: \(name)")
        }
    }

    let ownApp = NSRunningApplication.current
    var listReads = 0
    func listedApps() -> [NSRunningApplication] { listReads += 1; return [ownApp] }
    try check(observationApplication(ownApp, pid: getpid(), bundleID: "", listed: listedApps()) === ownApp
              && listReads == 0, "focused read uses direct PID sample")
    try check(observationApplication(nil, pid: getpid(), bundleID: "", listed: listedApps()) === ownApp
              && listReads == 1, "focused read cross-checks missing PID in one listing")
    try check(observationApplication(nil, pid: getpid(), bundleID: "", listed: [ownApp, ownApp]) == nil
              && observationApplication(nil, pid: getpid(), bundleID: "", listed: []) == nil,
              "no duplicate or absent application accepted")
    try check(observationApplication(ownApp, pid: getpid(), bundleID: "invalid.fixture.bundle", listed: listedApps()) == nil
              && observationApplication(ownApp, pid: -1, bundleID: "", listed: listedApps()) == nil
              && listReads == 1, "conflicting application never triggers another lookup")
    out(["ok": true, "checks": checks, "version": version, "guiRequired": false,
         "checkedEventSources": checkedEventSources, "unavailableEventSources": unavailableEventSources,
         "screenshotRegressionChecks": screenshotChecks])
}

// MARK: - 主命令
// MARK: - Deep AX actions (never activate or post mouse/keyboard events)
struct DeepAXQuery {
    var role: String?, title: String?, window: String?, nth = 1, maxNodes = 12000
}
struct DeepAXContext {
    let root: AXUIElement
    let app: NSRunningApplication
    let roots: [AXUIElement]
    let window: AXUIElement?
    let background: BGTarget?
}
func deepAXContext(_ appName: String?, window: String? = nil) throws -> DeepAXContext {
    var bg: BGTarget? = nil
    if bgMode { bg = try bgTarget(appHint: appName, titleHint: window) }
    let (root, app) = try axRoot(bg.map { "pid:\($0.pid)" } ?? appName)
    var wins: [AXUIElement]
    if let t = bg {
        guard let w = t.axWin else { try fail("Cannot resolve the locked window's AX element", code: 4) }
        wins = [w]; coordOrigin = t.frame.origin
    } else {
        wins = try boundedLegacyWindows(root, selected: nil, remaining: ScopedPressSearchBudget.maximumNodes)
        if let name = window {
            var matched: [AXUIElement] = []
            for win in wins {
                try checkCommandDeadline()
                guard let values = axValues(win, [kAXTitleAttribute] as CFArray), legacyAXReadComplete(values) else {
                    try fail("Deep AX window title unavailable; search incomplete.", code: 5)
                }
                if axs(clean(values[0]))?.localizedCaseInsensitiveContains(name) == true { matched.append(win) }
            }
            wins = matched
            if wins.isEmpty { try fail("Cannot find window: \(name)", code: 4) }
        }
    }
    return DeepAXContext(root: root, app: app, roots: wins.isEmpty ? [root] : wins, window: wins.first, background: bg)
}
private func completeDeepAXNode(_ element: AXUIElement, operation: String) throws -> AXNode {
    try checkCommandDeadline()
    guard let v = axValues(element, observationAttrs), legacyAXReadComplete(v),
          let role = axs(clean(v[0])) else {
        try fail("\(operation) metadata unavailable; search incomplete.", code: 5)
    }
    return AXNode(role: role, sub: axs(clean(v[1])),
                  texts: [v[2], v[3], v[4], v[5]].map { axs(clean($0)) },
                  frame: axFrame(v[6], v[7]), kids: [],
                  enabled: v[8] as? Bool, focused: v[9] as? Bool)
}

private func requireDeepAXOwner(_ element: AXUIElement, context: DeepAXContext) throws {
    var pid: pid_t = 0
    let status = AXUIElementGetPid(element, &pid)
    let owner = AXOwnerPID.classify(status: status, observed: pid, expected: context.app.processIdentifier)
    let reason: String
    switch owner {
    case .owned:
        if let target = context.background, !sameWindow(element, target) {
            throw XErr(msg: "Deep AX window ownership unavailable; search incomplete.", code: 5,
                       hint: "The provider PID matches, but the selected window relationship is not proven. Inspect the target; do not retry or substitute another input route.")
        }
        return
    case .unavailable(let code):
        reason = "AXUIElementGetPid failed (AXError \(code))."
    case .invalid:
        reason = "The provider did not return a valid positive PID."
    case .differentProcess:
        reason = "The element belongs to a different process than the requested application."
    }
    throw XErr(msg: "Deep AX ownership unavailable; search incomplete.", code: 5,
               hint: "\(reason) No action is authorized by this search. Inspect the target; do not substitute another input route.")
}

func deepAXChildText(_ parent: AXUIElement, context: DeepAXContext, total: inout Int) throws -> [String] {
    let limit = min(ScopedPressSearchBudget.maximumLabelNodes, total)
    let initial = try boundedLegacyAttribute(parent, kAXChildrenAttribute, remaining: limit, width: limit, operation: "Deep AX label")
    var seen = Set<AXUIElement>([parent]), stack: [(AXUIElement, Int)] = [], result: [String] = []
    var admitted = 0
    for child in initial where seen.insert(child).inserted {
        stack.append((child, 0)); admitted += 1; total -= 1
    }
    while let (child, depth) = stack.popLast() {
        try checkCommandDeadline()
        try requireDeepAXOwner(child, context: context)
        let node = try completeDeepAXNode(child, operation: "Deep AX label")
        if node.role == "AXStaticText" { result += node.texts.prefix(3).compactMap { $0 } }
        if depth < ScopedPressSearchBudget.maximumLabelDepth {
            let remaining = min(limit - admitted, total)
            let nested = try boundedLegacyAttribute(child, kAXChildrenAttribute, remaining: remaining, width: remaining, operation: "Deep AX label")
            for item in nested where seen.insert(item).inserted {
                stack.append((item, depth + 1)); admitted += 1; total -= 1
            }
        }
    }
    return result
}

func deepAXSearch(_ context: DeepAXContext, _ query: DeepAXQuery, pressableOnly: Bool = false,
                  popupMenus: Bool = false, matchLimit: Int? = nil) throws -> (els: [AXUIElement], rows: [[String: Any]], visited: Int) {
    guard ScopedPressSearchBudget.validNodeLimit(query.maxNodes),
          matchLimit.map({ $0 > 0 && $0 <= query.maxNodes }) ?? true,
          context.roots.count <= query.maxNodes else {
        try fail("Deep AX search budget/index must fit 1...12000.", code: 4)
    }
    var seen = Set<AXUIElement>(), queue: [AXUIElement] = []
    for root in context.roots where seen.insert(root).inserted { queue.append(root) }
    var head = 0, els: [AXUIElement] = [], rows: [[String: Any]] = []
    var labelBudget = ScopedPressSearchBudget.maximumTotalLabelNodes
    while head < queue.count {
        try checkCommandDeadline()
        let el = queue[head]; head += 1
        try requireDeepAXOwner(el, context: context)
        let node = try completeDeepAXNode(el, operation: "Deep AX search")
        if popupMenus, node.role == "AXMenuBar" { continue }
        if popupMenus, node.role == "AXWindow", let win = context.background?.axWin,
           !CFEqual(el, win), !(node.sub?.contains("Menu") ?? false) { continue }
        let roleOK = query.role.map { node.role.caseInsensitiveCompare($0) == .orderedSame } ?? true
        let actionOK = !pressableOnly || pressableRoles.contains(node.role) || interactiveRoles.contains(node.role)
        if roleOK && actionOK {
            var texts = node.texts.compactMap { $0 }
            if !candidateMatches(role: node.role, wantedRole: query.role, texts: texts, title: query.title, contains: true) {
                texts += try deepAXChildText(el, context: context, total: &labelBudget)
            }
            if candidateMatches(role: node.role, wantedRole: query.role, texts: texts, title: query.title, contains: true) {
                els.append(el)
                var row: [String: Any] = ["index": els.count, "role": node.role,
                    "title": node.texts[0] ?? node.texts[1] ?? texts.first ?? "",
                    "description": node.texts[1] ?? "", "value": node.texts[2] ?? "",
                    "enabled": node.enabled ?? true, "focused": node.focused ?? false]
                if let f = node.frame { row["frame"] = context.background == nil ? f : relFrame(f) }
                rows.append(row)
                if els.count == matchLimit { return (els, rows, head) }
            }
        }
        let children = try boundedLegacyAttribute(el, kAXChildrenAttribute, remaining: query.maxNodes - queue.count,
                                                  width: ScopedPressSearchBudget.maximumChildren, operation: "Deep AX search")
        for child in children where seen.insert(child).inserted { queue.append(child) }
    }
    return (els, rows, head)
}

// Focused press and popup searches: exact child slices, no silently truncated
// ordered prefix. Other legacy search routes retain their existing behavior.
func scopedPressChildren(_ element: AXUIElement, remaining: Int, width: Int, operation: String = "Scoped press") throws -> [AXUIElement] {
    var count: CFIndex = 0
    let status = AXUIElementGetAttributeValueCount(element, kAXChildrenAttribute as CFString, &count)
    if status == .attributeUnsupported || status == .noValue { return [] }
    guard status == .success, count >= 0 else {
        try fail("\(operation) child count unavailable; search incomplete; \(operation == "Scoped press" ? "no press sent." : (operation.hasPrefix("Scoped popup") ? "no selection sent by this search; menu opening may already have occurred. Inspect before retrying." : "search refused; earlier scroll steps may have occurred. Inspect before retrying."))", code: 5)
    }
    guard ScopedPressSearchBudget.permitsChildren(count, remaining: remaining, width: width) else {
        try fail("\(operation) search budget exhausted; \(operation == "Scoped press" ? "no press sent." : (operation.hasPrefix("Scoped popup") ? "no selection sent by this search; menu opening may already have occurred. Inspect before retrying." : "search refused; earlier scroll steps may have occurred. Inspect before retrying."))", code: 5)
    }
    guard count > 0 else { return [] }
    var raw: CFArray?
    guard AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, 0, count, &raw) == .success,
          let nodes = raw as? [AXUIElement], nodes.count == count else {
        try fail("\(operation) child slice unavailable; search incomplete; \(operation == "Scoped press" ? "no press sent." : (operation.hasPrefix("Scoped popup") ? "no selection sent by this search; menu opening may already have occurred. Inspect before retrying." : "search refused; earlier scroll steps may have occurred. Inspect before retrying."))", code: 5)
    }
    return nodes
}

func scopedPressNode(_ element: AXUIElement, operation: String = "Scoped press") throws -> AXNode {
    guard let node = observationNode(element), node.role != "?" else {
        try fail("\(operation) metadata unavailable; search incomplete; \(operation == "Scoped press" ? "no press sent." : (operation.hasPrefix("Scoped popup") ? "no selection sent by this search; menu opening may already have occurred. Inspect before retrying." : "search refused; earlier scroll steps may have occurred. Inspect before retrying."))", code: 5)
    }
    return node
}

private func scopedPressChildText(_ element: AXUIElement, target: BGTarget, total: inout Int, operation: String = "Scoped press") throws -> [String] {
    let limit = min(ScopedPressSearchBudget.maximumLabelNodes, total)
    let initial = try scopedPressChildren(element, remaining: limit, width: limit, operation: operation)
    var seen = Set<AXUIElement>([element]), stack: [(AXUIElement, Int)] = [], result: [String] = []
    var admitted = 0
    for child in initial where seen.insert(child).inserted {
        stack.append((child, 0)); admitted += 1; total -= 1
    }
    // Retain legacy reverse-child DFS order for descendant captions.
    while let (child, depth) = stack.popLast() {
        guard sameWindow(child, target) else { continue }
        let node = try scopedPressNode(child, operation: operation)
        if node.role == "AXStaticText" { result += node.texts.prefix(3).compactMap { $0 } }
        if depth < ScopedPressSearchBudget.maximumLabelDepth {
            let remaining = min(limit - admitted, total)
            let nested = try scopedPressChildren(child, remaining: remaining, width: remaining, operation: operation)
            for item in nested where seen.insert(item).inserted {
                stack.append((item, depth + 1)); admitted += 1; total -= 1
            }
        }
    }
    return result
}

private func boundedScopedPressSearch(_ context: DeepAXContext, _ query: DeepAXQuery, list: Bool, allowedRoles: Set<String>? = nil, pressableOnly: Bool = true, operation: String = "Scoped press", subtree: AXUIElement? = nil) throws -> (els: [AXUIElement], rows: [[String: Any]], visited: Int) {
    guard let target = context.background, let window = target.axWin,
          ScopedPressSearchBudget.validNodeLimit(query.maxNodes),
          list || query.nth <= query.maxNodes else {
        try fail("\(operation) requires a window and node budget 1...12000; nth must fit the budget.", code: 4)
    }
    let root = subtree ?? window
    guard sameWindow(root, target) else { try refuseFocusScope("Search subtree is outside the selected window.") }
    var queue = [root], seen = Set<AXUIElement>([root])
    var head = 0, els: [AXUIElement] = [], rows: [[String: Any]] = []
    var labelBudget = ScopedPressSearchBudget.maximumTotalLabelNodes
    while head < queue.count {
        try checkCommandDeadline()
        let el = queue[head]; head += 1
        guard sameWindow(el, target) else { continue }
        let node = try scopedPressNode(el, operation: operation)
        let roleOK = query.role.map { node.role.caseInsensitiveCompare($0) == .orderedSame } ?? true
        if roleOK && (allowedRoles?.contains(node.role) ?? (!pressableOnly || pressableRoles.contains(node.role) || interactiveRoles.contains(node.role))) {
            var texts = node.texts.compactMap { $0 }
            if !candidateMatches(role: node.role, wantedRole: query.role, texts: texts, title: query.title, contains: true) {
                texts += try scopedPressChildText(el, target: target, total: &labelBudget, operation: operation)
            }
            if candidateMatches(role: node.role, wantedRole: query.role, texts: texts, title: query.title, contains: true) {
                els.append(el)
                var row: [String: Any] = ["index": els.count, "role": node.role,
                    "title": node.texts[0] ?? node.texts[1] ?? texts.first ?? "",
                    "description": node.texts[1] ?? "", "value": node.texts[2] ?? "",
                    "enabled": node.enabled ?? true, "focused": node.focused ?? false]
                if let f = node.frame { row["frame"] = relFrame(f) }
                rows.append(row)
                // The explicit ordinal needs only the complete preceding
                // search prefix, not proof that no later matches exist.
                if !list && els.count == query.nth { return (els, rows, head) }
            }
        }
        let children = try scopedPressChildren(el, remaining: query.maxNodes - queue.count,
                                                width: ScopedPressSearchBudget.maximumChildren, operation: operation)
        for child in children where seen.insert(child).inserted { queue.append(child) }
    }
    return (els, rows, head)
}

private let waitTextAttrs = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, "AXIdentifier"] as CFArray

/// Only complete, successful traversal proves absence. A positive match
/// needs just the complete preceding prefix, not the unvisited remainder.
private func deepAXHasText(_ context: DeepAXContext, _ query: DeepAXQuery) throws -> Bool {
    guard let needle = query.title?.lowercased(), !needle.isEmpty,
          ScopedPressSearchBudget.validNodeLimit(query.maxNodes),
          context.roots.count <= query.maxNodes else {
        try fail("Deep AX text search requires nonempty text and valid budget.", code: 4)
    }
    var seen = Set<AXUIElement>(), queue: [AXUIElement] = []
    for root in context.roots where seen.insert(root).inserted { queue.append(root) }
    var head = 0
    while head < queue.count {
        try checkCommandDeadline()
        let element = queue[head]; head += 1
        try requireDeepAXOwner(element, context: context)
        guard let values = axValues(element, waitTextAttrs), legacyAXReadComplete(values) else {
            try fail("Deep AX text metadata unavailable; search incomplete.", code: 5)
        }
        if values.contains(where: { axs(clean($0))?.lowercased().contains(needle) == true }) { return true }
        let children = try boundedLegacyAttribute(element, kAXChildrenAttribute, remaining: query.maxNodes - queue.count,
                                                  width: ScopedPressSearchBudget.maximumChildren, operation: "Deep AX text")
        for child in children where seen.insert(child).inserted { queue.append(child) }
    }
    return false
}
func deepAXParseQuery() throws -> DeepAXQuery {
    var q = DeepAXQuery()
    q.role = option("--role"); q.title = option("--title"); q.window = option("--window") ?? option("--window-title")
    _ = flag("--contains") // Deep searches always include substring and child text matching.
    if let raw = option("--nth") ?? option("--index") {
        guard let n = Int(raw), n > 0 else { try fail("--nth / --index must be a positive, 1-based integer") }
        q.nth = n
    }
    if let raw = option("--max-nodes") {
        guard let n = Int(raw), ScopedPressSearchBudget.validNodeLimit(n) else { try fail("--max-nodes budget must be 1...12000") }; q.maxNodes = n
    }
    if q.title == nil, args.count > 1 { q.title = args[1] }
    return q
}
func deepAXPress(_ context: DeepAXContext, _ query: DeepAXQuery, el: AXUIElement, asynchronous: Bool, worker: Bool = false, messageTimeoutMs: Int? = nil) throws -> String {
    if let expected = commandFocusLock { try verifyFocusTarget(expected) }
    if let target = context.background, !sameWindow(el, target) {
        try fail("AX press target cannot be associated with the locked process/window", code: 4)
    }
    if asynchronous && !worker {
        // A dispatch queue dies with a standalone CLI. An independent core process keeps
        // AXPress alive while its native menu tracks; it inherits no client/daemon pipes.
        let process = Process()
        process.executableURL = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        let path = try boundedAsyncAXPath(root: context.root, target: el)
        let argv = ["__ax-press", "--pid", String(context.app.processIdentifier), "--path", path.map(String.init).joined(separator: ","),
                    "--role", str(el, kAXRoleAttribute) ?? "", "--label", label(el)] + (context.background.map { ["--worker-window-id", String($0.windowId)] } ?? [])
        process.arguments = argv
        var environment = ProcessInfo.processInfo.environment; environment["XYZLCU_DAEMON"] = "0"; environment["XYZLCU_AX_PRESS_WORKER"] = "1"
        environment["XYZLCU_AX_WORKER_FOCUS"] = commandFocusLock?.focusSession
        environment["XYZLCU_AX_WORKER_DEADLINE_MS"] = activeCommandDeadline.map { String($0.milliseconds) }
        try checkCommandDeadline()
        process.environment = environment // Never queue a blocking menu action behind the caller in the daemon.
        process.standardInput = FileHandle.nullDevice; process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        if commandFocusLock != nil {
            guard let executable = process.executableURL?.path else { try fail("Missing AX worker executable.", code: 6) }
            try launchScopedPressWorker(executable: executable, argv: argv, environment: environment, messageTimeoutMs: messageTimeoutMs)
        } else { try process.run() }
        return "ax-press-async"
    }
    let error = try deadlineAXPerform(el, kAXPressAction as CFString)
    guard error == .success else { try fail("AXPress failed (\(error.rawValue)); no mouse/keyboard fallback was sent", code: 5) }
    return "ax-press"
}
func deepAXScrollAreas(_ context: DeepAXContext) throws -> [AXUIElement] {
    var q = DeepAXQuery(); q.role = "AXScrollArea"
    if commandFocusLock != nil {
        return try boundedScopedPressSearch(context, q, list: true, pressableOnly: false, operation: "Scoped scroll").els
    }
    return try deepAXSearch(context, q).els
}
func deepAXNearestScrollArea(_ el: AXUIElement, context: DeepAXContext) -> AXUIElement? {
    var current: AXUIElement? = el
    var seen = Set<AXUIElement>()
    for _ in 0..<60 {
        guard let e = current, seen.insert(e).inserted else { break }
        if let target = context.background, commandFocusLock != nil, !sameWindow(e, target) { return nil }
        if str(e, kAXRoleAttribute) == "AXScrollArea" { return e }
        if let w = context.window, CFEqual(w, e) { break }
        current = axElement(attr(e, kAXParentAttribute))
    }
    return nil
}
func deepAXSetScroll(_ area: AXUIElement, dx: Double, dy: Double, fraction: Double? = nil) throws -> [String: Any]? {
    var axes: [String: Any] = [:], verified = true
    for (axis, delta, attribute, dimension) in [("vertical", dy, kAXVerticalScrollBarAttribute, "h"), ("horizontal", dx, kAXHorizontalScrollBarAttribute, "w")] where delta != 0 {
        guard let bar = axElement(attr(area, attribute)), axSettable(bar, kAXValueAttribute),
              let before = (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue else { continue }
        let lo = (attr(bar, kAXMinValueAttribute) as? NSNumber)?.doubleValue ?? 0
        let hi = (attr(bar, kAXMaxValueAttribute) as? NSNumber)?.doubleValue ?? 1
        guard hi > lo else { continue }
        let visible = frame(area)?[dimension] ?? 0
        let children = try boundedLegacyAttribute(area, kAXChildrenAttribute, remaining: LegacyAXBudget.children,
                                                 width: LegacyAXBudget.children, operation: "Deep AX scroll geometry")
        let content = children.filter { str($0, kAXRoleAttribute) != "AXScrollBar" }.compactMap { frame($0)?[dimension] }.max() ?? visible
        let step = fraction.map { $0 * (hi - lo) } ?? (content > visible ? delta * 40 / Double(content - visible) * (hi - lo) : delta * 0.1 * (hi - lo))
        let target = min(hi, max(lo, before - step))
        guard try optionalDeadlineAXSet(bar, kAXValueAttribute as CFString, NSNumber(value: target)) else { continue }
        sleepMs(60)
        let after = (attr(bar, kAXValueAttribute) as? NSNumber)?.doubleValue
        let axisVerified = after.map { abs($0 - target) <= max(0.001, (hi - lo) * 0.01) } ?? false
        axes[axis] = ["before": before, "requested": target, "after": after as Any? ?? NSNull(), "verified": axisVerified]
        verified = verified && axisVerified
    }
    guard !axes.isEmpty else { return nil }
    return ["scrollArea": describe(area), "axes": axes, "verified": verified]
}
func deepAXVisible(_ el: AXUIElement, context: DeepAXContext) -> Bool {
    guard let f = frame(el), f["w", default: 0] > 0, f["h", default: 0] > 0 else { return false }
    var visibleRect = CGRect(x: f["x", default: 0], y: f["y", default: 0], width: f["w", default: 0], height: f["h", default: 0])
    var current = axElement(attr(el, kAXParentAttribute))
    for _ in 0..<60 {
        guard let e = current else { break }
        let role = str(e, kAXRoleAttribute) ?? ""
        if ["AXScrollArea", "AXWindow", "AXWebArea"].contains(role), let cf = frame(e), cf["w", default: 0] > 0, cf["h", default: 0] > 0 {
            let clip = CGRect(x: cf["x", default: 0], y: cf["y", default: 0], width: cf["w", default: 0], height: cf["h", default: 0])
            visibleRect = visibleRect.intersection(clip)
            if visibleRect.isNull || visibleRect.isEmpty { return false }
        }
        if let w = context.window, CFEqual(w, e) { break }
        current = axElement(attr(e, kAXParentAttribute))
    }
    return true
}

let usage = """
xyzlcu — XYZ Local Computer Use：macOS 图形界面控制
  capabilities --json | identity-observe --pid N --json | identity-check --request-fd N --json
  screenshot --assurance practical --request-fd N --output-dir DIR --json
  普通操作遵循 0.7.1 兼容策略，不提供 identity-proof 或受保护应用策略的保证。
  check [--probe | --permission accessibility|screen-recording|input-monitoring]
  check --permission screen-recording --probe-window  仅在已专注窗口内存中实测截图，不返回画面
  ax [App] [--focus web|content|window] [--text] [--max 250] [--depth 32]  dump 是 ax 的别名
  observe --wait-for TEXT [--min-texts 1] [--stable-ms 400] [--timeout-ms 5000]  等待专注网页文字稳定
  act --ref '#N' --action press --expected-title TITLE --wait-for TEXT  仅按一次，核对新增的稳定网页文字
  request (只查看授权状态) | request --permission accessibility|screen-recording|input-monitoring [--open] | whoami
  set-text "App" [--role R] [--title T] [--contains] [--index N | --ref N] "text"  （settext 的别名；AX 聚焦后写值并核对）
  press "App" ["title substring"] [--role R] [--nth N] [--list] [--async] [--ax-timeout-ms N]  （超时仅限显式异步专注操作）
  select "App" --popup "title" --item "menu text" [--nth N] [--timeout 5]
  scroll-to "App" --role R --title T [--contains] | scroll dx dy --ax [--app App] [--role R] [--title T]
  wait-text "App" "substring" [--timeout 5] [--gone]
  observe ["App"] [--max 80] [--snapshot | --since TOKEN] [--guard-refs] [--delta]  读取当前窗口控件摘要，可省略与上一次完全相同的摘要
    专注窗口可加 --controls-only 跳过字段值和静态文本，--hints 提示同名和空名控件的位置
             --delta  先在专注窗口读一次完整摘要，再用 --delta --since TOKEN 读取变化片段
             --wait-change-ms 1..2000  和 --delta --since 一起用，按原选项等待变化，读取 wait.status 区分结果
             --guard-refs  专注窗口中返回一次写入有效的 #N@UUID，须使用同一 MCP 或守护进程，重新观察后失效
  selftest  无 GUI / 权限的纯逻辑自测
  AX 目标可用 --pid N 替代应用名；输入结果带 frontmostBefore / frontmostAfter
  输入安全: 无锁全局输入须 --allow-global 或 --app/--pid 已在前台；每次事件前复核，失败 lock 后须 unlock/重新 lock
  输入时序: --hold ms（点击默认 60，按键默认 30）；XYZLCU_CLICK_HOLD；移动后 hover 等待 75 ms
  速度档位: --speed normal|fast|turbo|instant|hyper（默认 normal，也可用 XYZLCU_SPEED）；fast: hover 15 / 点击 20 / 按键 10 ms，turbo: hover 5 / 点击 10 / 按键 5 ms，instant: hover 0 / 点击 1 / 按键 1 ms，hyper: 全部等待 0、合并输入、跳过叠加动画（拖拽步进 normal 8 / fast 5 / turbo 3 / instant 0 / hyper 0 ms）；显式 --hold / --delay 优先；replay --speed N 仍是数字倍率
  speed get | speed set hyper | status     读取 / 设置速度档，status 同时报告守护进程与实时流
  截图大小: screenshot --max-side N（限制最长像素边）
  screenshot [path] [--scale 0.5] [--display N] [--format png|jpg|heic] [--quality 0.7] [--fast] [--cli]
             [--window "App" [--title 标题] | --window-id N] [--region x,y,w,h]   （N 来自 windows 的 id）      （--fast = jpg、质量 0.6、缩放 0.5，给智能体用最快）
             [--compact]  （--compact = jpg、质量 0.7、最长边 1280 像素，体积小、传输快，给智能体看）
             [--base64 | --stdout] [--out path] [--timing] [--private]   --base64/--stdout 在内存里出图（默认 jpg），不写文件；--private 只截目标窗口
             [--diff]  只返回和上一次 --diff 截图相比变了的区域（没变就不出图；需要守护进程）
  click x y [--right] [--double] | move x y | drag x1 y1 x2 y2 | scroll dx dy
  type "文字" [--app "App"] [--window 标题] [--via auto|ax|events|pid|paste]   （输出 JSON，path = 实际走的路）
       后台：type --background --pid PID "文字" [--role AXTextArea] [--title 标题] [--contains] [--index N] [--ref N] [--append | --replace]
       （没指定输入框时先用应用焦点输入框；焦点不是可输入元素时自动找窗口里的 AXTextArea/AXTextField/AXComboBox/AXSearchField。默认在光标处插入，--append 追加到末尾，--replace 整体替换）
  key cmd+shift+4 [--app "App"] [--via auto|events|menu|pid]    （auto：事件流卡住时改按对应菜单项 / 直接投递给进程）
       后台：key --background --app App return [--role R] [--title T] [--id I] [--contains] [--ref N] [--unminimize-restore]
  click --background [--app App] x y | click --background --role AXButton --title 保存 | click --background --id ID | click --ocr "Save"
  scroll --background dx dy [--at x,y] [--via auto|ax|pid]
  drag --background x1 y1 x2 y2 | stroke --background --points "x1,y1;x2,y2;..." [--steps N] [--duration-ms N]
  locate [--text TEXT | --title T | --role R | --id I] [--window-id N] [--exact | --contains]
      [--ax-only] [--point]     find a unique control, optionally highlight without clicking
  locate --buttons [--window-id N]  suggest up to eight distinct native button labels without screenshots
  locate-click ... [--background] [--expect-match MATCH]   exact label by default; reviewed matches require AXPress
  checked-click x y --target LABEL [--role R] [--app App] [--window-id N] [--background] [--max-drift-pt N]
  click x y --verify-target LABEL                         AX-checked click; snaps when the vision point drifted
  stream start|stop|status|frame [--fps 2-10] [--quality 0.6] [--window-id N | --display N | --app App]
  live [--provider openai|gemini] [--fps 5] [--quality 0.6] [--max-duration 120] [--window-id N] [--audio] [--yes]
  plan [--json JSON | FILE] [--continue-on-error]         local wait/assert/action steps, no extra LLM round-trip
  --lane NAME                                            isolate focus/lock/clone state; default lane matches previous behaviour
  ocr [--app App | --pid N | --window-id N] [--private] [--region x,y,w,h] [--lang zh-Hans,en-US] [--query TEXT] [--contains] [--join-lines]
             --join-lines  只读合并同排相邻文字，保留来源编号，--min-confidence 为 0 到 1。合并框不能直接用于点击
             --fast        选用 Vision 快速模式，须用 --lang 指定本机支持的语言，例如 en-US
  dom status|query|text|click|type|eval [--cdp-port N] [--selector CSS] [--text TEXT] [--safari] [--allow-eval]
  mobile devices|screenshot|tap|swipe|type|key|open-url|launch --platform ios|android [--device ID]
  guide-mode status|on|off     菜单栏 / 文件级 Guide 只读开关（也可用 XYZLCU_MODE=guide）
  loop-reset                 清除循环熔断与接管标记并恢复派发
  insert "App" "文字" | settext "App" [--role R] [--title T|--id I] [--window 窗口] "文字" | value "App" [...]
                        （辅助功能直接写值，不经过键盘事件；--via paste = 剪贴板 + 菜单「粘贴」，会恢复剪贴板）
  menu "App" "文件>存储" [--exact] [--window 标题] [--activate]   按可用菜单项（每级可写 文件|File，--exact 区分大小写及省略号）
  menu --pid PID "文件>存储" --inspect [--exact]   只读应用菜单的可用状态与标记，不激活、不切窗、不按下
  menu --pid PID --inspect --shortcut cmd+s   只读查找唯一的原生菜单快捷键，禁用项也可查询
  record [--out f.jsonl] [--duration 60] [--no-moves]   只监听地录制键鼠（不拦截输入，Ctrl-C 结束）
  replay f.jsonl [--speed 2] [--no-keys] [--force]       回放录制（事件流卡住时默认拒绝）
  apps | open "App" | activate "App" | hide "App" | windows [--app "App" | --pid PID] [--all]
  displays | movewin "App" x y [--w W --h H] [--title 标题]
  ax ["App"] [--depth N] [--menu] | press "App" "按钮标题"
  ax ["App"] --compact [--menu] [--text] [--max 300]   只列可操作控件：[编号] 角色 "标题" ="值" @中心x,y（给智能体，省 token）
  find "App" [--role AXButton] [--title 保存] [--contains] [--index N|--all] [--window 标题] [--menu]
  click-el "App" --role AXButton --title 保存 [--click] [--right] [--double]
  click-el --ref N ["App"]   按上一次 observe / ax --compact 的编号点（需要守护进程或 MCP；支持 #N）
  observe 会发布结构化 elements[#N]；act --ref #N --action press|set_text 会在动作前复核角色/范围/进程
    从 observe --guard-refs --delta 取得完整编号后，act 可加 --observe 读取同一窗口的新变化
  value --ref REF --equals -- "预期值"  用受保护编号只读核对普通文本框，不输出实际内容
  dry-run --ref #N [--action press|set_text]  解析目标并高亮，不派发
  guide --ref #N [--label TEXT] [--circle]    只指向/圈出目标，不执行输入
  agent-control status|allow|deny|takeover|stop|resume|confirm-on
  emergency-stop             停止后续派发；已发出的动作不会撤回
  bench [--runs N]           六段延迟表（observe/transport/dispatch/appResponse/verify/total）
  replay --timing [latency.jsonl]  打印最近命令的六段延迟表；replay 录制文件 仍回放事件
  session-scope status|allow BUNDLE...|clipboard on|off|clear
                             可选应用白名单与剪贴板守卫，与 lock 叠加；空白名单表示不额外限制
  screenshot --private ...   只截目标窗口，拒绝显示器裁剪回退；无关窗口不会进入画面
  XYZLCU_MODE=guide          会话级 Guide：拒绝一切会改界面的命令
  XYZLCU_OVERLAY_IN_CAPTURE=1  调试时让光标/键盘克隆出现在截图里（默认对截图隐藏）
  XYZLCU_TAKEOVER_GUARD=0    关闭物理鼠标接管中止（默认：移动超过 30px 停止后续派发）
  XYZLCU_LOOP_BREAKER=0      关闭重复点击/重复输入循环熔断
  wait "App" --title X [--role R] [--timeout 5] [--gone]   |   wait 毫秒 | sleep 毫秒
  range-control --range-id ID [--expected-value OLD --set-value NEW]
  web-choice --web-group NAME --item ITEM --before-title OLD --after-title NEW
  table-rows --table-id ID [--row-offset N --row-limit N]
  table-rows --table-id ID --select-index N --expected-cell TEXT
  table-rows --table-id ID --scroll-fraction F
  worker-status [TASK_UUID]   Inspect latest scoped async AX receipt (not business success)
  worker-ack TASK_UUID --accept-uncertainty
                              Acknowledge unresolved receipt only; no retry or cancellation
  XYZLCU_SESSION=agent-name xyzlcu focus start --window-id ID --no-border
  xyzlcu schedule < plan.json  # named-session AX-only tasks, bounded local scheduler
  xyzlcu schedule-status BATCH_ID | schedule-history | schedule-recover BATCH_ID
  xyzlcu schedule-service [--checkpoint NAME]  # local multi-client Unix socket supervisor
  xyzlcu schedule-serve  # local multi-batch NDJSON stream
  xyzlcu schedule-watch BATCH_ID --timeout-ms 1000  # local NDJSON snapshots
  xyzlcu schedule-cancel BATCH_ID | schedule-archive BATCH_ID | schedule-archive-history
                        Independent named AX-only agent; use unique names per client
  file-panel [App] [--location NAME | --filename NAME | --select-path PATH | --row-select-path PATH | --expand-path PATH | --cancel | --confirm-path PATH | --open-path PATH]
                        Inspect or operate a proven attached open-file panel in focus mode
  --assert-no-contention  Fail if XYZLCU posts global events, moves the shared pointer, or the frontmost app changes. User pointer drift during background work is reported, not asserted.
  --allow-global  Explicit global-input opt-in (no environment bypass)
  --allow-foreground  Per-command escape from strict locked foreground policy
  lock --app "App" [--window-title 标题 | --window-id N | --pid P] [--unsafe] | lock --status | unlock
                 锁定一个窗口（后台模式）：之后 screenshot / click / type / key / scroll / ax / find / click-el 只作用于它，
                 坐标相对窗口左上角，不动真实鼠标、不激活应用；结果里 route = 实际走的路（ax-press / pid-mouse / pid-keys …）
                 drag / move / activate 等需要前台的命令会被拒绝，除非加 --allow-foreground；--no-lock 让单条命令忽略锁定
  --background / XYZLCU_BACKGROUND=1   不锁定也走后台路线（目标：--app App [--window-title 标题]）
  cursor | version | taps（诊断输入卡顿） | check（权限 + 各输入路径健康状态）
  batch [--continue-on-error] [--speed normal|fast|turbo|instant|hyper] [脚本文件 | -c '步骤; 步骤']
        （从 stdin、文件或 -c/--command 内联步骤逐行读取命令，一次调用执行多步；可重复 -c。
         连续动作请打包进一次 batch，例如 xyzlcu batch -c 'open Safari' -c 'key cmd+l; type example.com; key return'）
  更新升级: update [--check|--apply] 检查 GitHub 新版本（写入 ~/.xyzlcu/update-status.json）；upgrade [--yes] [--force] 校验 SHA-256 与 Developer ID 后一键升级
  守护进程: 没有守护进程时第一条命令会自动在后台启动常驻守护进程（XYZLCU_AUTOSTART=0 关闭）；serve --status / --stop
  读取界面: 先用 ax --compact / observe（无障碍文本树）判断，需要看像素时再用 screenshot --compact（jpg 质量 0.7，最长边 1280）
  run [--continue-on-error] 'click 10 20; type 你好; key return'
  serve [--background | --status | --stop]  常驻守护进程（~/.xyzlcu/sock），之后的命令自动转发给它，更快
                             （已经在运行时直接返回 0；--background 在后台启动并等它就绪）
  mcp                        以 stdio MCP 服务器运行（给只支持 MCP 的客户端，如 Claude Desktop）
  focus start [--app App | --pid PID] [--window-id ID] [--no-border] | focus switch --window-id ID | focus status | focus stop
                             绑定当前或指定窗口，默认显示动态边框。
  mcp-config                 输出 MCP 客户端 JSON 配置，不修改任何配置文件
  cache [status] | cache clean [--dry-run] [--no-legacy]  查看或清理 ~/.xyzlcu 下的旧截图、临时缓存与 latency.jsonl 多余历史（只保留最新 1000 条）；并清理旧版本残留（macctl、xyzlcu-<版本>、~/.local/lib/xyzlcu、saved-* 备份、XYZLCU Agent.app 等）；不会删除当前安装、回滚版本、运行状态与配置
  doctor --mcp               检查 MCP 四层就绪：二进制与签名、stdio 握手、只读 focus_status、Codex 或插件注册。二进制或握手失败时退出码为 1；未注册或被停用只警告，退出码仍为 0
  通用选项: --delay N  事件间隔毫秒（默认 2，也可用环境变量 XYZLCU_DELAY）；--speed normal|fast|turbo|instant|hyper  速度档位（默认 normal，也可用 XYZLCU_SPEED）
  环境变量: XYZLCU_DAEMON=0 不用守护进程；=1 必须用守护进程
            MCP 设为 1 时只向已运行的同版守护进程发工具请求。独立会话和仅限本地的工具使用 0。
            XYZLCU_EVENTS_HEALTH=bad 模拟事件流卡住（测试备用路径）；XYZLCU_TAP_THRESHOLD_MS 卡住阈值（默认 1000）
            XYZLCU_PREWARM=1 守护进程启动时预开主屏截图流（默认关闭）；XYZLCU_PREWARM_SCALES 预开哪些缩放（默认 1,0.5）
            XYZLCU_PREWARM_IDLE 预开的流闲置多少秒关闭（默认 600）
            XYZLCU_STREAM=0 不用常驻截图流；XYZLCU_STREAM_IDLE 闲置多少秒关闭（默认 20）
            XYZLCU_AUTO_RESTART=0 守护进程版本比客户端旧时不自动重启它
            XYZLCU_PNG=imageio 用系统 PNG 编码器；XYZLCU_PNG_LEVEL 压缩级别 1–9（默认 1）
            XYZLCU_CONNECT_WAIT_MS 守护进程正在启动时最多等多久（默认 3000）；XYZLCU_CORE 客户端调用的主程序路径
"""
let version = "2.0.0-dev.2026122901"
var inBatch = false
let startedAt = Date()

func commandVerb(_ argv: [String]) -> String? {
    var i = 0
    while i < argv.count && ["--hold", "--delay", "--speed"].contains(argv[i]) { i += 2 }
    return i < argv.count ? argv[i] : nil
}
// Full AX dumps emit lines during traversal. Hold this command's output until
// its original focus binding is checked again, including for direct CLI calls.
func publishFocusedRead(_ focus: LockInfo, _ read: () throws -> Void) throws {
    let previous = outBuf
    let previouslyEmitted = inputResultEmitted
    let previousRefs = axRefs, previousPID = axRefsPid
    let savedSnapshots = axRefSnapshots
    let savedIncomplete = compactObservationIncomplete
    let savedGeneration = axRefGeneration
    let savedBaseline = lastObservationBaseline
    outBuf = ""
    do {
        try read()
        try verifyFocusTarget(focus)
    } catch {
        outBuf = previous
        inputResultEmitted = previouslyEmitted
        axRefs = previousRefs
        axRefsPid = previousPID
        axRefSnapshots = savedSnapshots
        compactObservationIncomplete = savedIncomplete
        axRefGeneration = savedGeneration
        lastObservationBaseline = savedBaseline
        throw error
    }
    let verified = outBuf ?? ""
    outBuf = previous
    if outBuf != nil { outBuf! += verified } else { print(verified, terminator: "") }
}
/// A refused queue step can fail before execute() sees its arguments.
/// Never attach another request's foreground snapshot or input counts.
private func resetCommandReceipt() {
    globalEventsCreated = 0; globalEventsPosted = 0
    latestDispatchedAXTask = nil
    inputFrontmostBefore = nil; inputPointerBefore = nil; inputResultEmitted = false
    observedContention = false; contentionAssertFailed = false; assertNoContention = false; actionProducesVerification = false
}

func execute(_ argv: [String]) throws {
    resetCommandReceipt()
    let previousDeadline = activeCommandDeadline
    activeCommandDeadline = try beginCommandDeadline()
    defer { activeCommandDeadline = previousDeadline }
    let previousLane = activeLane
    defer { activeLane = previousLane }
    var argv = try applyLane(from: argv)
    // The alias must follow the exact same focus, guide and read policies.
    if argv.first == "dump" { argv[0] = "ax" }
    defer { keyTargetPid = nil; verifiedGlobalTarget = nil }
    try checkCommandDeadline()
    let verb = commandVerb(argv)
    commandPointerStart = cursorPos()
    pendingLoopAction = nil
    agentMovedSharedPointer = false
    try guardGuideSession(verb, argv: argv)
    // Explicit reset must remain reachable after a stop. Queued operations
    // are checked separately before entry and may not clear a stop.
    if let verb, !commandIsReadOnly(argv), argv != ["loop-reset"],
       !["dry-run", "guide", "agent-control", "emergency-stop", "help", "bench", "session-scope", "guide-mode", "ocr"].contains(verb) {
        drainRunLoop()
        try guardUserTakeover(mutating: true)
        try guardAgentMutationAdmission()
        try guardActionLoop(verb: verb, argv: argv)
    }
    if let verb, ReadIsolationPolicy.commands.contains(verb), envv("XYZLCU_READ_ISOLATION_MS") != nil {
        throw XErr(msg: "Explicit read isolation requires a current daemon and a supported standalone read; no local or batch fallback.",
                   code: 6, policyCode: "READ_ISOLATION_UNAVAILABLE")
    }
    let changesLock = verb == "unlock" || (verb == "lock" && argv != ["lock", "--status"]) ||
                      (verb == "focus" && argv != ["focus", "status"])
    let mutation = try changesLock ? acquireLockMutation() : nil
    defer { if let mutation { close(mutation) } }
    var pendingBaseline: PrevFrame?
    let initialLock = readLock()
    let workerEnv = ProcessInfo.processInfo.environment
    if let expected = workerEnv["XYZLCU_SCHEDULED_SESSION"] {
        guard namedAgentSession != nil, SchedulerPlan.permits(argv),
              let pid = workerEnv["XYZLCU_SCHEDULED_PID"], let window = workerEnv["XYZLCU_SCHEDULED_WINDOW"],
              let birth = workerEnv["XYZLCU_SCHEDULED_BIRTH"],
              let deadline = workerEnv["XYZLCU_SCHEDULED_DEADLINE_MS"].flatMap(Int64.init),
              let now = SocketExchangeBudget.monotonicMilliseconds(), now < deadline,
              isolatedReadBindingMatches(initialLock, session: expected, pid: pid, window: window, birth: birth) else {
            throw XErr(msg: "Original scheduled binding or deadline unavailable.", code: 4, policyCode: "SCHEDULED_SCOPE_UNAVAILABLE")
        }
    }
    if let expected = workerEnv["XYZLCU_READ_WORKER_SESSION"] {
        guard ReadIsolationPolicy.accepts(argv),
              let pid = workerEnv["XYZLCU_READ_WORKER_PID"],
              let window = workerEnv["XYZLCU_READ_WORKER_WINDOW"],
              let birth = workerEnv["XYZLCU_READ_WORKER_BIRTH"],
              isolatedReadBindingMatches(initialLock, session: expected, pid: pid, window: window, birth: birth) else {
            throw XErr(msg: "Original read-worker focus binding unavailable.", code: 4, policyCode: "FOCUS_TARGET_UNAVAILABLE")
        }
    }
    commandFocusLock = initialLock?.focusSession == nil ? nil : initialLock
    defer { commandFocusLock = nil }
    try enforceNamedSession(argv, focus: commandFocusLock)
    let focusedWrites: Set<String> = ["click", "click-el", "scroll", "type", "key",
        "set-text", "settext", "insert", "press", "select", "scroll-to", "file-panel", "table-rows", "web-choice", "range-control", "act",
        "locate-click", "locate_click", "checked-click", "checked_click"]
    let options = argv.prefix { $0 != "--" }
    unminimizeRestoreFlag = options.contains("--unminimize-restore")
    defer { unminimizeRestoreFlag = false }
    let readOnlyPanel = verb == "file-panel" &&
        Set(options).isDisjoint(with: ["--location", "--filename", "--select-path", "--row-select-path", "--open-path", "--expand-path", "--confirm-path", "--cancel"])
    let readOnlyTable = verb == "table-rows" && !options.contains("--select-index") && !options.contains("--scroll-fraction")
    let readOnlyRange = verb == "range-control" && !options.contains("--expected-value") && !options.contains("--set-value")
    let needsTransaction = commandFocusLock != nil && verb.map(focusedWrites.contains) == true &&
        !readOnlyPanel && !readOnlyTable && !readOnlyRange && !changesLock
    let transactionFD = try needsTransaction ? acquireLockMutation() : nil
    defer { if let transactionFD { close(transactionFD) } }
    // Preserve existing stale-target error precedence. The command will still
    // verify its captured binding before any action.
    let appFD: Int32?
    if needsTransaction, let focus = commandFocusLock,
       focusTargetAdmitted(focus, restoreRequested: argv.contains("--unminimize-restore")) {
        appFD = try acquireAppTransaction(focus.pid)
    } else { appFD = nil }
    activeFocusMutationFD = transactionFD
    activeAppMutationFD = appFD
    namedMutationPID = namedAgentSession != nil && needsTransaction ? commandFocusLock?.pid : nil
    defer {
        activeFocusMutationFD = nil; activeAppMutationFD = nil; namedMutationPID = nil
        if let appFD { close(appFD) }
    }
    try verifyNamedMutationForeground()
    if appFD != nil, let focus = commandFocusLock {
        // Revalidate after acquiring both gates, before claiming ownership.
        // This also migrates an existing pre-reservation focus on first write.
        try verifyFocusTarget(focus)
        try reserveFocusedWindow(focus)
    }
    // executeCommand verifies the captured binding after route-specific refusals.
    if axRefsFocusSession != commandFocusLock?.focusSession {
        resetCompactRefs(pid: 0)
        lastObservationBaseline = nil
        axRefsFocusSession = commandFocusLock?.focusSession
    }
    // A preview is reusable. A guarded mutation may have reached the app even
    // when a provider or post-dispatch check failed. Never re-arm it on error.
    defer {
        if axRefGeneration?.usedForMutation == true { resetCompactRefs(pid: 0) }
    }
    let commandStarted = ProcessInfo.processInfo.systemUptime
    do {
        if let focus = commandFocusLock, let verb,
           ["ax", "observe", "find", "value", "wait", "wait-text", "locate"].contains(verb) {
            do {
                try publishFocusedRead(focus) { try executeCommand(argv, initialLock: initialLock, pendingBaseline: &pendingBaseline) }
            } catch {
                if verb == "observe", options.contains("--wait-for") { resetCompactRefs(pid: 0) }
                throw error
            }
        } else {
            try executeCommand(argv, initialLock: initialLock, pendingBaseline: &pendingBaseline)
        }
        // Refusals throw, so reaching here means the command completed; record it
        // for the loop breaker, then clear so a later command in the same MCP
        // process cannot inherit a stale pending action.
        commitActionLoop()
        pendingLoopAction = nil
        let elapsed = (ProcessInfo.processInfo.systemUptime - commandStarted) * 1000
        if let verb, !["screenshot", "selftest", "bench"].contains(verb) {
            appendLatencySample(.init(command: verb, observeMs: nil, transportMs: daemonMode ? 0 : nil,
                                      dispatchMs: elapsed, appResponseMs: nil, verifyMs: nil, totalMs: elapsed))
        }
    }
    catch {
        pendingLoopAction = nil
        reportGuardedFailure(error)
        if changesLock && verb == "lock" && readLock()?.focusSession == nil && !focusFailed() {
            do { try writeLockFailure() }
            catch { try fail("Lock failed and tombstone could not be persisted: \(error)", code: 6) }
        }
        throw error
    }
    if inputFrontmostBefore != nil {
        let evidence = contentionEvidence([:])
        if var meta = binMeta.flatMap({ $0.data(using: .utf8) }).flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any] {
            meta.merge(evidence) { _, new in new }; binMeta = jsonText(meta)
        }
        if assertNoContention && contentionAssertFailed {
            binOut = nil
            try fail("contention detected", code: 6)
        }
    }
    // A caller can retry a failed export or contention check against the last
    // successful frame, even when the failed command already captured new pixels.
    if let frame = pendingBaseline {
        commitBaseline(frame)
    }
}
func executeCommand(_ argv: [String], initialLock: LockInfo?, pendingBaseline: inout PrevFrame?) throws {
if argv.first == "doctor" {
    try fail("doctor 只能直接运行：xyzlcu doctor --mcp。守护进程不提供这项诊断。", code: 1)
}
let statusRequest = argv == ["request"]
if initialLock == nil, let verb = commandVerb(argv),
   ["ax", "observe", "screenshot", "find", "value", "wait", "wait-text", "record", "lock", "unlock", "locate"].contains(verb),
   argv != ["lock", "--status"], focusFailed() {
    throw XErr(msg: "专注窗口选择失败。重新运行 focus start，或用 focus stop 结束后重试。", code: 6, policyCode: "LOCK_FAILED")
}
if commandFocusLock != nil, let verb = commandVerb(argv) {
    let options = argv.prefix { $0 != "--" }
    if !Set(options).isDisjoint(with: ["--allow-global", "--allow-foreground", "--no-lock", "--unsafe"]) {
        try refuseFocusScope("专注模式固定在所选窗口，不接受解除窗口限制的选项。")
    }
    if ["unlock", "record", "replay", "activate", "open", "hide", "movewin", "move", "drag", "menu"].contains(verb)
        || (verb == "request" && !statusRequest)
        || (verb == "lock" && argv != ["lock", "--status"])
        || (verb == "screenshot" && options.contains("--assurance") && !options.contains("--consumer")) {
        try refuseFocusScope("此命令不在专注窗口内执行。使用 focus status 查看会话，使用 focus stop 结束。")
    }
}
if try handleIdentityCLI(argv) { return }
if argv.first == "cache" { exit(runCacheCommand(Array(argv.dropFirst()))) }
if argv.first == "agent-control" { try executeAgentControl(Array(argv.dropFirst())); return }
if argv.first == "emergency-stop" { try executeAgentControl(["emergency-stop"]); return }
if argv.first == "bench" { try executeBenchCommand(Array(argv.dropFirst())); return }
if argv.first == "session-scope" { try executeSessionScope(Array(argv.dropFirst())); return }
if let first = argv.first, ["act", "dry-run", "guide"].contains(first) {
    // These routes run before the normal CLI argument setup. Do not inherit
    // the previous request's cached target, PID, lock override or --force.
    args = []
    commandTargetPid = nil
    bgCache = nil
    noLock = false
    bgMode = initialLock != nil
    coordOrigin = nil
}
if argv.first == "dry-run" { try executePreviewCommand(Array(argv.dropFirst()), mode: .dryRun); return }
if argv.first == "guide" { try executePreviewCommand(Array(argv.dropFirst()), mode: .guide); return }
if argv.first == "act" { try executeActCommand(Array(argv.dropFirst())); return }
if argv.first == "focus" { try executeFocus(Array(argv.dropFirst())); return }
if argv.first == "worker-status" { try reportAXWorker(argv); return }
if argv.first == "worker-ack" { try acknowledgeAXWorker(argv); return }
if argv.first == "mcp-config" {
    guard argv.count == 1 else { try fail("mcp-config 不接受参数") }
    // Resolve this executable in the current process, never through a daemon:
    // exported configuration must not accidentally refer to a stale service.
    let executable = selfExecutablePath()
    guard executable.hasPrefix("/") else { try fail("无法确定当前可执行文件的绝对路径") }
    var server: [String: Any] = ["command": executable, "args": ["mcp"]]
    if let name = namedAgentSession { server["env"] = ["XYZLCU_SESSION": name, "XYZLCU_DAEMON": "0"] }
    let serverName = namedAgentSession.map { "xyzlcu-" + $0 } ?? "xyzlcu"
    let config: [String: Any] = ["mcpServers": [serverName: server]]
    let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    guard let text = String(data: data, encoding: .utf8) else { try fail("无法编码 MCP 配置") }
    emit(text)
    return
}
inputFrontmostBefore = nil; inputResultEmitted = false
forceProbe = false
args = argv
commandTargetPid = nil; keyTargetPid = nil; explicitGlobalApp = nil; verifiedGlobalTarget = nil
allowGlobalInput = false; expectedFrontName = nil; commandHasLock = false
try validateOptionValues(argv)
if let i = argumentOptionIndex("--app") { explicitGlobalApp = args[i + 1] }
try configureTiming(argv)
guard !args.isEmpty else { return }
let cmd = args.removeFirst()
try checkGuardedRefRoute(cmd, options: args.prefix { $0 != "--" })
commandTargetPid = nil; keyTargetPid = nil
if argumentOptionIndex("--pid") != nil {
    guard let raw = option("--pid"), let p = Int32(raw), p > 0 else { try fail("--pid requires a positive integer") }
    commandTargetPid = p
}
allowGlobalInput = flag("--allow-global"); expectedFrontName = option("--expect-front")
if cmd != "windows", let pid = commandTargetPid, let index = argumentOptionIndex("--app"), index + 1 < args.count {
    let explicit = args[index + 1]
    guard findApp(explicit)?.processIdentifier == pid else { try fail("--app conflicts with --pid; selectors must identify the same process", code: 4) }
}
let positionalTargets: Set<String> = ["ax", "find", "press", "click-el", "set-text", "settext", "insert", "value", "menu", "wait", "wait-text", "select", "scroll-to", "observe", "file-panel"]
if positionalTargets.contains(cmd), let p = commandTargetPid { args.insert("pid:\(p)", at: 0) }
else if positionalTargets.contains(cmd), let a = option("--app") { args.insert(a, at: 0) }
if ["type", "key", "click", "lock"].contains(cmd), let p = commandTargetPid { _ = option("--app"); args.insert(contentsOf: ["--app", "pid:\(p)"], at: args.firstIndex(of: "--") ?? args.endIndex) }
// 后台 / 锁定窗口模式：--background、XYZLCU_BACKGROUND=1，或者有 xyzlcu lock（--no-lock 让这一条命令不管锁定）
bgCache = nil; coordOrigin = nil; screenshotExtra = nil
allowForeground = flag("--allow-foreground"); noLock = flag("--no-lock")
unminimizeRestoreFlag = flag("--unminimize-restore")
let bgFlag = flag("--background")
let heldLock = commandFocusLock ?? readLock()
commandHasLock = !noLock && heldLock != nil
bgMode = bgFlag || envv("XYZLCU_BACKGROUND") == "1" || (!noLock && heldLock != nil)
inputPolicy = InputPolicy(background: bgMode, unsafeLock: !noLock && (heldLock?.unsafe ?? false),
                          allowGlobal: allowGlobalInput, allowForeground: allowForeground)
bgCaptureOnly = false
bgAllowOffscreenAX = bgMode && ["type", "key", "click", "scroll", "ax", "value", "ocr", "find", "click-el", "locate", "locate-click", "locate_click", "drag", "stroke", "plan"].contains(cmd)
if unminimizeRestoreFlag { bgAllowOffscreenAX = true }
if bgAllowOffscreenAX { bgCaptureOnly = true }
assertNoContention = flag("--assert-no-contention")
    let actionCommands: Set<String> = ["click", "click-el", "move", "drag", "stroke", "scroll", "type", "key", "set-text", "settext", "insert", "menu", "press", "select", "file-panel", "scroll-to", "activate", "open", "hide", "movewin", "replay", "request", "__ax-press", "locate-click", "locate_click", "checked-click", "checked_click"]
if let expected = commandFocusLock, actionCommands.contains(cmd), !statusRequest {
    if cmd == "key" {
        let route = argumentOptionIndex("--via").map { args[$0 + 1] } ?? envv("XYZLCU_KEY_VIA")
        if route?.lowercased() == "menu" { try refuseFocusScope("应用菜单栏属于整个应用。请使用专注窗口内的控件。") }
    }
    if let pid = commandTargetPid, pid != expected.pid { try refuseFocusScope("指定的 PID 与专注窗口不匹配。") }
    try verifyFocusTarget(expected)
}
actionProducesVerification = actionCommands.contains(cmd) && !statusRequest
if actionProducesVerification { try guardLockFailure() }
// Capture evidence for every JSON command, including diagnostics and refused actions.
if !["selftest", "version", "--version", "-v", "help", "--help", "-h", "mcp", "serve"].contains(cmd) {
    inputFrontmostBefore = frontmostInfo(); inputPointerBefore = cursorPos()
}
if noLock, let held = heldLock, !held.unsafe, !allowForeground && !allowGlobalInput {
    try refuseGlobal("--no-lock would bypass the strict window lock. Unlock first, or explicitly use --allow-foreground / --allow-global with this command.")
}
if FileManager.default.fileExists(atPath: lockPath()), heldLock == nil, !lockFailed(),
   !["unlock", "lock", "help", "--help", "version", "--version", "selftest"].contains(cmd) {
    try fail("refused: invalid lock file; explicitly unlock or replace the lock before continuing", code: 6)
}
// Reject explicit global routes before TCC checks or AX focus changes.
if inputPolicy.strict && !inputPolicy.permitsGlobal {
    let viaIndex = argumentOptionIndex("--via")
    let via = viaIndex.flatMap { $0 + 1 < args.count ? args[$0 + 1].lowercased() : nil }
        ?? envv(cmd == "type" ? "XYZLCU_TYPE_VIA" : "XYZLCU_KEY_VIA")?.lowercased()
    if ["click", "type", "key", "insert", "set-text", "settext"].contains(cmd),
       let route = via, ["hid", "events", "paste"].contains(route) {
        try refuseGlobal("The requested \(route) route uses global HID input or the shared pasteboard. Use AX/pid, or explicitly --allow-global for this command.")
    }
}
// Deny obvious global routes before permission checks, focus changes or event construction.
let rawVia = argumentOptionIndex("--via").map { args[$0 + 1].lowercased() }
    ?? envv(cmd == "type" ? "XYZLCU_TYPE_VIA" : "XYZLCU_KEY_VIA")?.lowercased() ?? "auto"
let hasNamedTarget = explicitGlobalApp != nil || commandTargetPid != nil
// replay --timing only prints the read-only latency table; it never injects input.
let replayTimingOnly = cmd == "replay" && argumentOptionIndex("--timing") != nil
let explicitBg = bgFlag || envv("XYZLCU_BACKGROUND") == "1"
let globalCommand = ["move", "activate", "open", "movewin"].contains(cmd)
    || (cmd == "drag" && !explicitBg)
    || (cmd == "stroke" && !bgMode)
    || (cmd == "replay" && !replayTimingOnly)
    || (cmd == "request" && argumentOptionIndex("--open") != nil)
    || (cmd == "menu" && argumentOptionIndex("--activate") != nil)
    || (cmd == "click" && !bgMode)
    || (cmd == "scroll" && !bgMode && !hasNamedTarget && argumentOptionIndex("--ax") == nil)
    || (["type", "key"].contains(cmd) && !bgMode && !hasNamedTarget && (["hid", "events"].contains(rawVia) || (cmd == "key" && rawVia == "auto")))
if globalCommand {
    if ["activate", "open", "movewin", "request", "menu"].contains(cmd) {
        // The destination is resolved below, before any window mutation.
        _ = try validateGlobalRoute()
    } else {
        try guardGlobalInput()
    }
}
// These commands accept a named safety target in addition to their positional arguments.
if ["move", "drag", "activate", "open", "movewin", "replay"].contains(cmd) && !bgMode {
    _ = option("--app")
    if ["activate", "open"].contains(cmd), args.isEmpty {
        if let name = explicitGlobalApp { args.append(name) }
        else if let pid = commandTargetPid {
            args.append(cmd == "open" ? (NSRunningApplication(processIdentifier: pid)?.bundleURL?.path ?? "pid:\(pid)") : "pid:\(pid)")
        }
    }
}
bgFront0 = bgMode ? frontPid() : 0; bgCur0 = bgMode ? cursorPos() : .zero; bgBt0 = Date()
if bgMode && !statusRequest && ["activate", "open", "hide", "movewin", "replay", "request", "record", "move"].contains(cmd) { try bgRefuse(cmd) }
if bgMode && cmd == "menu" && argumentOptionIndex("--activate") != nil { try bgRefuse("menu --activate") }
if bgMode && ["activate", "hide", "movewin"].contains(cmd) {
    let t = try bgTarget(appHint: args.first)
    if !args.isEmpty { args[0] = "pid:\(t.pid)" }
}

switch cmd {
case "selftest": try runSelftest()
case "observe":
    let webRead = try WebReadRuntime.parse(&args)
    let prior = option("--since")
    let waitChange = option("--wait-change-ms")
    let guarded = flag("--guard-refs")
    let delta = flag("--delta")
    let profile = ObservationProfile(controlsOnly: flag("--controls-only"), hints: flag("--hints"))
    let snapshot = flag("--snapshot") || prior != nil
    if let prior, !ObservationDelta.validSnapshotToken(prior) {
        try fail("observe --since requires the snapshot token from an earlier observation", code: 4)
    }
    let rawLimit = option("--max")
    if let rawLimit, guarded || delta || profile.custom {
        guard let value = Int(rawLimit), (1...ObservationDelta.maximumRows).contains(value) else {
            try fail("observe --max must be an integer in 1...300 for this output.", code: 4)
        }
    }
    let limit = min(ObservationDelta.maximumRows, max(1, Int(rawLimit ?? "80") ?? 80))
    try rejectUnknownOptions("observe")
    guard args.count <= 1 else { try fail("observe takes at most one target app.", code: 4) }
    if webRead != nil && (delta || profile.controlsOnly || waitChange != nil) {
        try fail("Web text sampling cannot be combined with delta, wait-change or controls-only.", code: 4)
    }
    if let waitChange {
        guard delta, let prior, waitChange.utf8.allSatisfy({ (48...57).contains($0) }),
              let ms = Int(waitChange), (1...ObservationChangeWait.maximumMilliseconds).contains(ms) else {
            try fail("observe --wait-change-ms requires 1...2000, --delta and --since TOKEN.", code: 4)
        }
        out(try waitForObservationChange(appName: args.first, limit: limit, prior: prior,
                                         guarded: guarded, profile: profile, milliseconds: ms))
    } else {
        out(try observeWindow(appName: args.first, limit: limit, snapshot: snapshot, prior: prior,
                              guarded: guarded, delta: delta, profile: profile, webRead: webRead))
    }
case "lock":
    // xyzlcu lock --app Safari [--window-title 标题 | --window-id N]   |   lock --status   |   unlock
    if flag("--status") {
        try rejectUnknownOptions("lock --status")
        if lockFailed() { out(["locked": false, "state": "lock-failed", "code": "LOCK_FAILED"]); break }
        guard let l = readLock() else {
            if FileManager.default.fileExists(atPath: lockPath()) { out(["locked": true, "valid": false, "strict": true, "error": "invalid lock file", "hint": "Explicitly unlock or replace the lock."]) }
            else { out(["locked": false]) }
            break
        }
        var o: [String: Any] = ["locked": true, "app": l.app, "pid": Int(l.pid), "windowId": Int(l.windowId), "window": l.title, "since": Int(l.at), "unsafe": l.unsafe, "strict": !l.unsafe]
        if let info = cgWindowInfo(l.windowId) {
            let r = cgBounds(info)
            o["windowFrame"] = ["x": Int(r.minX), "y": Int(r.minY), "w": Int(r.width), "h": Int(r.height)]
            o["onScreen"] = (info[kCGWindowIsOnscreen as String] as? Bool) ?? false
        } else { o["windowGone"] = true }
        out(o); break
    }
    let appName = option("--app") ?? args.first
    let unsafe = flag("--unsafe")
    let title = option("--window-title") ?? option("--title")
    let wid: Int?
    if let raw = option("--window-id") {
        guard let n = UInt32(raw), n > 0 else { try fail("--window-id requires a positive window number") }; wid = Int(n)
    } else { wid = nil }
    if title != nil && wid != nil { try fail("Choose --window-title or --window-id") }
    try rejectUnknownOptions("lock")
    guard let a = appName else { try fail("用法: xyzlcu lock --app App [--window-title 标题 | --window-id N]  |  lock --status  |  unlock") }
    guard let app = findApp(a) else { try fail("找不到应用: \(a)", code: 4) }
    let (w, r, t) = try pickWindow(app, title: title, id: wid)
    try guardSessionScope(bundleId: app.bundleIdentifier)
    try writeLock(LockInfo(pid: app.processIdentifier, app: app.xName ?? a, bundleId: app.bundleIdentifier ?? "", windowId: w, title: t, at: Date().timeIntervalSince1970, unsafe: unsafe))
    if !unsafe {
        if #available(macOS 14.0, *) { for value in liveStreams.values { (value as? LiveStream)?.stop() } }
        liveStreams.removeAll(); prewarmKeys.removeAll()
    }
    let target = BGTarget(pid: app.processIdentifier, app: app, appName: app.xName ?? a,
                          windowId: w, frame: r, title: t, locked: true)
    let hasAXWindow = MacPermission.accessibility.granted && target.axWin != nil
    out(["locked": true, "strict": !unsafe, "unsafe": unsafe, "app": app.xName ?? a, "pid": Int(app.processIdentifier), "windowId": Int(w), "window": t,
         "windowFrame": ["x": Int(r.minX), "y": Int(r.minY), "w": Int(r.width), "h": Int(r.height)], "axWindow": hasAXWindow,
         "note": "之后的 screenshot / click / type / key / scroll / ax / find / click-el 只作用于这个窗口，坐标相对窗口左上角，不动鼠标、不激活应用；xyzlcu unlock 解除"])
case "unlock":
    let had = readLock()
    try writeLock(nil)
    out(["locked": false, "was": had.map { h -> Any in ["app": h.app, "windowId": Int(h.windowId), "window": h.title] as [String: Any] } ?? NSNull()])
case "help", "-h", "--help": emit(usage)
case "version", "--version", "-v": emit("xyzlcu \(version)")
case "check":
    let probeWindow = flag("--probe-window")
    forceProbe = flag("--probe")
    defer { forceProbe = false }
    let permission = try permissionOption()
    guard !probeWindow || permission == .screenRecording else {
        try fail("Use check --permission screen-recording --probe-window on a focused window.")
    }
    try rejectUnknownOptions("check")
    guard args.isEmpty else { try fail("check 只接受 --probe 或 --permission。") }
    guard permission == nil || !forceProbe else { try fail("check 请分别使用 --permission 和 --probe。") }
    let host = responsibleProcessInfo()
    var o = permissionRequestReport(nil, checking: permission.map { [$0] } ?? MacPermission.allCases,
                                    backgroundHost: backgroundPermissionHost(host))
    o["responsibleProcessInfo"] = host
    o["responsibleProcess"] = responsiblePid(getpid()).map { pathOf($0) } ?? "unknown"
    o["binary"] = selfExecutablePath(); o["version"] = version; o["daemon"] = daemonMode
    if let preflight = o["screenRecording"] as? Bool {
        o["screenRecordingPreflight"] = preflight
        let result = try windowCaptureReport(preflight: preflight, probe: probeWindow, previousDenial: lastSCKDenied)
        if result["verified"] as? Bool == true { lastSCKDenied = false }
        o["windowCapture"] = result
        if result["status"] as? String == "denied" || result["status"] as? String == "previouslyDenied" {
            o["screenRecording"] = false
            o["permissionDiagnostic"] = windowCaptureDenial().msg
            o["screenCapturePermissionFailure"] = windowCaptureDenial().msg
        } else if result["status"] as? String == "permissionChanged" {
            o["screenRecording"] = false
            o["screenCapturePermissionFailure"] = "Permission changed during the probe. Check again before capture."
        }
    }
    if let commands = o["requestCommands"] as? [String: String], !commands.isEmpty {
        o["permissionDiagnostic"] = "Authorization host: \(host["name"] ?? "unknown"). Choose the command under requestCommands for the feature you need."
    } else if o["settingsGuidance"] != nil {
        o["permissionDiagnostic"] = "Follow settingsGuidance for the permission your operation needs, then check it again in this session."
    }
    if permission != nil { out(o); break }

    cachedHealth = nil  // 全量诊断重新读取输入路径
    let h = inputHealth()
    forceProbe = false
    let ax = o["accessibility"] as? Bool == true
    o["screenLocked"] = screenLocked(); o["keyboardBlockedBy"] = h.keyboardBlockedBy; o["tapThresholdMs"] = tapThresholdMs()
    o["paths"] = [
        "events": ["healthy": h.keyboardOK, "probeMs": h.keyboardProbeMs.map { $0.isFinite ? ($0 * 10).rounded() / 10 : -2 } as Any,
                   "desc": "CGEvent 发到系统 HID 事件流（会经过所有主动拦截的事件监听）"],
        "mouse": ["healthy": h.mouseOK, "blockedBy": h.mouseBlockedBy, "probeMs": h.mouseProbeMs.map { $0.isFinite ? ($0 * 10).rounded() / 10 : -2 } as Any],
        "ax": ["available": ax, "desc": "辅助功能直接写值 / 按按钮（insert、settext、press、type --via ax），不经过事件流"],
        "menu": ["available": ax, "desc": "按 pid 读菜单栏并 AXPress 菜单项，不激活应用（menu、key --via menu）"],
        "pid": ["available": ax, "desc": "CGEventPostToPid 直接投递到应用进程（type/key --via pid、--app）"],
        "paste": ["available": ax, "desc": "剪贴板 + 菜单「编辑>粘贴」，用后恢复剪贴板（--via paste）"],
        "record": ["available": o["inputMonitoring"] as? Bool == true || ax, "desc": "只监听的事件监听，不会挡住输入"],
    ] as [String: Any]
    o["typeOrder"] = h.keyboardOK ? ["ax（标准文本框）", "events"] : ["ax", "pid", "paste"]
    o["keyOrder"] = h.keyboardOK ? ["events"] : ["menu", "pid"]
    if let ov = h.override { o["healthOverride"] = ov }
    if !h.suspectedTapStats.isEmpty { o["suspectedTapStats"] = h.suspectedTapStats; o["note"] = "Historical tap latency is not proof of blocked input; health checks are passive and never post input." }
    if !h.staleBlockers.isEmpty { o["staleTapStats"] = h.staleBlockers; o["note"] = "这些监听的延迟统计偏高，但实测事件能正常走完（统计是历史值），按健康处理" }
    out(o)
case "request":
    let openPane = flag("--open"), permission = try permissionOption()
    try rejectUnknownOptions("request")
    guard args.isEmpty else { try fail("request 只接受 --permission 和 --open。") }
    let host = responsibleProcessInfo()
    var result = permissionRequestReport(permission, backgroundHost: backgroundPermissionHost(host))
    result["responsibleProcessInfo"] = host
    result["note"] = result["settingsGuidance"] != nil
        ? "Follow settingsGuidance for the permission your operation needs, then check it again in this session."
        : "macOS assigns access to the responsible host. requestCommands lists available requests for missing permissions."
    if openPane, let chosen = permission ?? MacPermission.allCases.first(where: { result[$0.field] as? Bool == false }) {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + chosen.settingsPane)!
        try guardActivation(findApp("com.apple.systempreferences"))
        result["openedPane"] = chosen.rawValue
        result["opened"] = NSWorkspace.shared.open(url)
    }
    out(result)
case "whoami":
    var chain: [[String: Any]] = []; var p = getpid()
    while p > 1 {
        var info = kinfo_proc(); var size = MemoryLayout<kinfo_proc>.size; var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, p]
        sysctl(&mib, 4, &info, &size, nil, 0)
        chain.append(["pid": Int(p), "path": pathOf(p)]); p = info.kp_eproc.e_ppid
    }
    let r = responsiblePid(getpid())
    out(["chain": chain, "responsiblePid": r.map { Int($0) } ?? -1, "responsiblePath": r.map { pathOf($0) } ?? "unknown", "daemon": daemonMode])
case "screenshot":
    let fast = flag("--fast")
    // --compact：给智能体看的轻量截图（jpg 质量 0.7，最长边 1280 像素），通常比默认 PNG 小 5～10 倍以上
    let compactShot = flag("--compact")
    let privateShot = flag("--private")
    let scale = try option("--scale").map(dbl) ?? ((fast && !compactShot) ? 0.5 : nil)
    let maxSide = try option("--max-side").map { raw -> Int in
        guard let n = Int(raw), n > 0 else { try fail("--max-side requires a positive integer") }; return n
    } ?? (compactShot ? 1280 : nil)
    let displayOption = option("--display")
    let display = Int(displayOption ?? "1") ?? 1
    let fmtOpt = try option("--format").map(ImgFormat.parse)
    let quality = try option("--quality").map(dbl) ?? ((fast && !compactShot) ? 0.6 : 0.7)
    let forceCLI = flag("--cli")
    let windowAppOption = option("--window"), windowIdOption = option("--window-id")
    if windowAppOption != nil && windowIdOption != nil { try fail("screenshot: choose --window or --window-id, not both", code: 4) }
    let windowId = try windowIdOption.map { raw -> Int in
        guard let n = UInt32(raw), n > 0 else { try fail("--window-id requires a positive window number", code: 4) }; return Int(n)
    }
    let winApp = windowAppOption ?? windowId.map { "#" + String($0) }, winTitle = option("--title")
    let targetTitle = option("--window-title") ?? winTitle
    var region: CGRect? = nil
    if let r = option("--region") {
        let v = try r.split(separator: ",").map { try dbl(String($0).trimmingCharacters(in: .whitespaces)) }
        guard v.count == 4, v[2] > 0, v[3] > 0 else { try fail("--region 格式: x,y,w,h（全局点坐标）") }
        region = CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
    }
    // --base64：图像放进 JSON；--stdout：原始字节写到标准输出（元数据到标准错误）。两者都不落盘，除非另给路径
    let b64 = flag("--base64"), toStdout = flag("--stdout"), timing = flag("--timing"), diff = flag("--diff")
    var winApp2 = winApp
    var targetApp = option("--app") ?? commandTargetPid.map { "pid:\($0)" }
    if let explicit = targetApp, let pid = commandTargetPid {
        guard let a = findApp(explicit), a.processIdentifier == pid else { try fail("screenshot: --app conflicts with --pid", code: 4) }
    }
    if let explicit = winApp, let app = targetApp {
        guard let a = findApp(app) else { try fail("找不到应用: \(app)", code: 4) }
        let (wid, _, _) = try appWindow(explicit, title: targetTitle)
        let owner = cgWindowInfo(wid)?[kCGWindowOwnerPID as String] as? Int
        if screenshotSelectorConflicts(explicitWindow: true, ownerPid: owner, targetPid: Int(a.processIdentifier)) {
            try fail("screenshot: window selector conflicts with --app/--pid", code: 4)
        }
        winApp2 = "#\(wid)"
    }
    if !bgMode && winApp2 == nil { winApp2 = targetApp }
    if region != nil && (winApp2 != nil || targetApp != nil) { try fail("screenshot: --region cannot be combined with a window/app/pid target", code: 4) }
    if displayOption != nil && (bgMode || winApp2 != nil || region != nil) { try fail("screenshot: --display cannot be combined with a window/background/region target", code: 4) }
    switch PrivateCapturePolicy.admit(privateMode: privateShot, hasWindowTarget: winApp2 != nil || bgMode || targetApp != nil,
                                      hasDisplay: displayOption != nil, hasRegion: region != nil, usedDisplayFallback: false) {
    case .failure(let error):
        try fail("screenshot --private refused: \(error.rawValue)", code: 4)
    case .success:
        break
    }
    if privateShot {
        if winApp2 == nil && !bgMode {
            if let app = targetApp { winApp2 = app }
            else { try fail("screenshot --private requires --window, --window-id, --app, --pid, or an active lock", code: 4) }
        }
        screenshotExtra = (screenshotExtra ?? [:]).merging(["private": true, "unrelatedWindowsMasked": true, "displayFallback": false]) { _, new in new }
    }
    if bgMode {
        if region != nil { try fail("Window-only background capture refuses --region; unlock for a desktop-region capture", code: 4) }
        bgCaptureOnly = true
        if let name = windowAppOption {
            guard let a = findApp(name) else { try fail("找不到应用: \(name)", code: 4) }
            if let explicit = targetApp {
                guard let b = findApp(explicit), a.processIdentifier == b.processIdentifier else { try fail("screenshot: --window conflicts with --app/--pid", code: 4) }
            }
            targetApp = "pid:\(a.processIdentifier)"
        }
        if targetApp == nil, let id = windowId, let info = cgWindowInfo(CGWindowID(id)), let pid = info[kCGWindowOwnerPID as String] as? Int { targetApp = "pid:\(pid)" }
        let t = try bgTarget(appHint: targetApp, titleHint: targetTitle, windowIdHint: windowId)
        if let title = targetTitle, !t.title.localizedCaseInsensitiveContains(title) { try fail("screenshot: title selector conflicts with the locked/target window", code: 4) }
        winApp2 = "#\(t.windowId)"
        screenshotExtra = (screenshotExtra ?? [:]).merging(["route": "sck-window", "background": true, "coords": "window", "app": t.appName, "pid": Int(t.pid), "locked": t.locked]) { _, new in new }
    }
    let given = try pathOption("--out", "-o") ?? args.first
    if let g = given, g.hasPrefix("-") { try fail("screenshot: 未知选项 \(g)（输出路径用 --out / -o 给出；以 - 开头的文件名写成 ./\(g)）") }
    if args.count > 1 { try fail("screenshot: 多余的参数 \(args.dropFirst().joined(separator: " "))") }
    // 格式：--format > 文件扩展名 > --fast / 内存出图用 jpg > png（无损，多线程编码）
    let format = fmtOpt ?? given.flatMap(ImgFormat.fromPath) ?? ((compactShot || fast || ((b64 || toStdout) && given == nil)) ? .jpeg : .png)
    let path = given ?? ((b64 || toStdout) ? nil : NSTemporaryDirectory() + "xyzlcu-\(Int(Date().timeIntervalSince1970 * 1000)).\(format.ext)")
    try rejectUnknownOptions("screenshot")
    try screenshot(path: path, scale: scale, display: display, region: region, window: winApp2.map { ($0, bgMode ? nil : targetTitle) },
                   format: format, quality: quality, forceCLI: forceCLI, base64: b64, toStdout: toStdout, timing: timing, diff: diff, maxSide: maxSide, pendingBaseline: &pendingBaseline)
case "click":
    try guardUnlocked(); let right = flag("--right"), double = flag("--double")
    if let verify = option("--verify-target") {
        args.append("--target"); args.append(verify)
        try executeCheckedClickCommand()
        break
    }
    let ocrClick = flag("--ocr")
    let confirmClick = flag("--confirm")
    if ocrClick {
        let query = option("--query") ?? args.joined(separator: " ")
        guard !query.isEmpty else { try fail("click --ocr requires the on-screen text to click", code: 4) }
        let contains = flag("--contains")
        try rejectUnknownOptions("click")
        let (hit, t) = try ocrFallbackHit(query: query, contains: contains)
        let g = CGPoint(x: hit.global.centerX, y: hit.global.centerY)
        let (route, info) = try withBackgroundWindowRestore(t) {
            try bgClick(t, g, right: right, double: double, via: "auto")
        }
        var extra = info
        extra["ocr"] = hit.object
        extra["routeHint"] = route
        bgOut(t, route, extra); break
    }
    if bgMode {
        let via = (option("--via") ?? "auto").lowercased()
        let clickRole = option("--role"), clickTitle = option("--title")
        let clickId = option("--id")
        let clickRef = option("--ref")
        let clickIndex = try legacyAXPositiveInt(option("--index") ?? "1", maximum: LegacyAXBudget.findNodes)
        let clickContains = flag("--contains")
        let t = try bgTarget(appHint: option("--app"), titleHint: option("--window-title"))
        if clickRole != nil || clickTitle != nil || clickId != nil || clickRef != nil {
            try rejectUnknownOptions("click")
            let (route, info) = try withBackgroundWindowRestore(t) {
                let el = try resolveBackgroundClickSelector(t, role: clickRole, title: clickTitle, identifier: clickId,
                                                            ref: clickRef, index: clickIndex, contains: clickContains)
                return try backgroundClickElement(t, el, right: right, confirm: confirmClick)
            }
            bgOut(t, route, info); break
        }
        try rejectUnknownOptions("click")
        try need(2, "click x y [--right] [--double] [--via auto|ax|pid|hid]   （锁定模式：x y 相对窗口左上角）")
        let clickX = try dbl(args[0]), clickY = try dbl(args[1])
        if ["pid", "hid", "events"].contains(via) { try guardPointerFree() }
        var g = CGPoint.zero
        let restored = try withBackgroundWindowRestore(t) { () -> (String, [String: Any]) in
            g = try bgGlobal(t, clickX, clickY)
            if via == "hid" || via == "events" {
                try guardGlobalInput(targetPid: t.pid)
                try click(g, right: right, double: double, clone: cursorClone(for: t))
                return ("events-hid", ["global": ["x": Int(g.x), "y": Int(g.y)]])
            }
            return try bgClick(t, g, right: right, double: double, via: via)
        }
        if restored.0 != "events-hid" {
            showCursorHighlight(.click, from: g, to: g, ripple: true,
                                button: CursorHighlightPolicy.button(right: right),
                                clicks: CursorHighlightPolicy.clickCount(double: double),
                                clone: cursorClone(for: t))
        }
        bgOut(t, restored.0, restored.1); break
    }
    let clickApp = option("--app")
    let clickVia = option("--via") ?? "hid"
    guard ["hid", "events", "auto"].contains(clickVia) else { try fail("Use --background for AX/pid clicks") }
    let clickPid = try clickApp.map { name -> pid_t in guard let app = findApp(name) else { try fail("找不到应用: \(name)") }; return app.processIdentifier }
    try rejectUnknownOptions("click")
    try need(2, "click x y [--right] [--double] [--app App]")
    try guardGlobalInput(targetPid: clickPid)
    try click(CGPoint(x: try dbl(args[0]), y: try dbl(args[1])), right: right, double: double,
              clone: clickPid.map(cursorClone(forPid:)) ?? cursorCloneForCommandTarget())
    var result: [String: Any] = ["ok": true, "route": "events-hid"]
    if let p = clickPid { result["pid"] = Int(p) }
    out(result)
case "move":
    try guardUnlocked()
    var bgT: BGTarget? = nil
    if bgMode { try bgRefuse("move（移动真实鼠标）"); bgT = try bgTarget(appHint: option("--app"), titleHint: option("--window-title")) }
    try rejectUnknownOptions("move")
    try need(2, "move x y")
    var p = CGPoint(x: try dbl(args[0]), y: try dbl(args[1]))
    try guardPointerFree()
    if let t = bgT { p = try bgGlobal(t, p.x, p.y); try bgForeground(t) }
    _ = try pointerPosition(x: p.x, y: p.y)
    try guardOngoingAgentMutation()
    try guardGlobalInput(targetPid: bgT?.pid, pointer: p)
    let highlightFrom = cursorPos()
    try guardPointerFree()
    guard eventSource != nil else {
        try failPolicy("No shared pointer event source. Pointer not moved.", code: 4, policy: "MOUSE_EVENT_CREATION_FAILED")
    }
    try checkCommandDeadline()
    guard CGWarpMouseCursorPosition(p) == .success else { try fail("Could not move pointer.", code: 4) }
    // The warp itself moved the shared pointer. The following event must
    // compare against this position, even in a series of distant moves.
    noteAgentPointer(p)
    guard CGAssociateMouseAndMouseCursorPosition(1) == .success else { try fail("Could not restore pointer association.", code: 4) }
    try mouse(.mouseMoved, p)
    showCursorHighlight(.move, from: highlightFrom, to: p,
                        clone: bgT.map(cursorClone(for:)) ?? cursorCloneForCommandTarget())
    if let t = bgT {
        bgOut(t, "events-hid-foreground")
    } else if daemonMode && envOverlay["XYZLCU_MCP_MOVE_RECEIPT"] == "1" {
        // The shared cursor may already be elsewhere by the time the MCP
        // client receives this response. Send the actual warp coordinate.
        out(["ok": true, "route": "events-hid", "lastPostedPointer": ["x": p.x, "y": p.y]])
    } else { emit("ok") }
case "drag":
    try executeStrokeCommand(dragShorthand: true)
case "stroke":
    try executeStrokeCommand(dragShorthand: false)
case "locate":
    try executeLocateCommand(click: false)
case "locate-click", "locate_click":
    try executeLocateCommand(click: true)
case "checked-click", "checked_click":
    try executeCheckedClickCommand()
case "stream":
    try executeStreamCommand(args)
case "live":
    try executeLiveCommand()
case "speed":
    try executeSpeedCommand(args)
case "status":
    try executeStatusCommand()
case "plan":
    try executePlanCommand(args)
case "scroll":
    try guardUnlocked()
    let explicitAX = flag("--ax")
    let axOnly = namedAgentSession != nil || explicitAX || (!bgMode && (commandTargetPid != nil || args.contains("--app")))
    if axOnly {
        let appOption = option("--app"), window = option("--window") ?? option("--window-title")
        let role = option("--role"), title = option("--title"), ref = option("--ref"), at = option("--at")
        let rawIndex = option("--nth") ?? option("--index") ?? "1"
        _ = flag("--contains"); _ = option("--via")
        guard let index = Int(rawIndex), index > 0 else { try fail("--nth / --index must be a positive integer") }
        var appName = appOption
        if args.count >= 3, Double(args[0]) == nil { appName = args.removeFirst() }
        try rejectUnknownOptions("scroll --ax")
        try need(2, "scroll dx dy --ax [--app App | --pid N] [--role R --title T | --ref N | --at x,y]")
        let dx = try dbl(args[0]), dy = try dbl(args[1])
        guard dx.isFinite && dy.isFinite else { try fail("Scroll deltas must be finite") }
        let context = try deepAXContext(appName, window: window)
        var element: AXUIElement? = nil
        var highlightAt: CGPoint? = nil
        if let raw = ref {
            let checked = try resolveCheckedCompactRef(raw, requireEnabled: false)
            guard axRefsPid == context.app.processIdentifier else { try fail("--ref requires current compact AX references for this process", code: 4) }
            element = checked.1
            if let t = context.background, !sameWindow(element!, t) { try fail("AX reference belongs to another window", code: 4) }
        } else if role != nil || title != nil {
            var q = DeepAXQuery(); q.role = role; q.title = title; q.nth = index
            let found = try commandFocusLock != nil
                ? boundedScopedPressSearch(context, q, list: false, pressableOnly: false, operation: "Scoped scroll")
                : deepAXSearch(context, q, matchLimit: index)
            guard found.els.indices.contains(index - 1) else { try fail("Cannot find AX scroll target", code: 4) }
            element = found.els[index - 1]
        } else if let point = at {
            let parts = point.split(separator: ",").compactMap { Double($0) }
            guard parts.count == 2, parts.allSatisfy({ $0.isFinite }) else { try fail("--at must be x,y") }
            let origin = context.background?.frame.origin ?? .zero
            let global: CGPoint
            if let target = context.background, commandFocusLock != nil {
                global = try bgGlobal(target, parts[0], parts[1])
            } else {
                global = CGPoint(x: parts[0] + origin.x, y: parts[1] + origin.y)
            }
            guard Float(global.x).isFinite, Float(global.y).isFinite else { try fail("Invalid scroll point", code: 4) }
            var hit: AXUIElement?
            if let target = context.background, commandFocusLock != nil {
                hit = try scopedScrollHit(target, global)
            } else {
                AXUIElementCopyElementAtPosition(context.root, Float(global.x), Float(global.y), &hit)
            }
            guard hit != nil else { try fail("No AX element at the requested scroll point", code: 4) }
            element = hit
            highlightAt = global
            if let t = context.background, let hit = hit, !sameWindow(hit, t) { try fail("AX scroll point belongs to another window", code: 4) }
        }
        let area: AXUIElement?
        if let el = element { area = deepAXNearestScrollArea(el, context: context) }
        else { area = try deepAXScrollAreas(context).max { (frame($0)?["w"] ?? 0) * (frame($0)?["h"] ?? 0) < (frame($1)?["w"] ?? 0) * (frame($1)?["h"] ?? 0) } }
        if let session = commandFocusLock, let area {
            try verifyFocusTarget(session)
            guard let target = context.background, sameWindow(area, target) else {
                try refuseFocusScope("Scroll area is outside the selected window.")
            }
        }
        guard let target = area, var result = try commandFocusLock != nil
            ? scopedSetScroll(target, context: context, dx: dx, dy: dy)
            : deepAXSetScroll(target, dx: dx, dy: dy) else {
            try fail("No settable AX scrollbar for this target; no mouse or scroll event was sent", code: 5)
        }
        result["pid"] = Int(context.app.processIdentifier); result["route"] = "ax-scrollbar"
        showScrollHighlight(at: highlightAt ?? axFrameCenter(element) ?? axFrameCenter(target) ?? cursorPos(), dx: dx, dy: dy,
                            clone: context.background.map(cursorClone(for:)) ?? cursorClone(for: context.app))
        lastInputAt = Date()
        if let t = context.background { bgOut(t, "ax-scrollbar", result) } else { out(result) }
        break
    }
    if bgMode {
        // 滚轮事件直接投递给应用进程，位置 = 窗口里的 --at x,y（默认窗口中心），不移动鼠标
        let t = try bgTarget(appHint: option("--app"), titleHint: option("--window-title"))
        let at = option("--at")
        let via = option("--via") ?? "auto"
        guard ["auto", "ax", "pid"].contains(via) else { try fail("--via 只能是 auto / ax / pid") }
        if via == "pid" { try guardPointerFree() }
        try rejectUnknownOptions("scroll")
        try need(2, "scroll dx dy [--at x,y] [--via auto|ax|pid]  （锁定模式：--at 相对窗口，默认窗口中心；auto 先设 AX 滚动条，再投递滚轮）")
        let scrollRestore: BackgroundControlPolicy.RestorePlan
        switch BackgroundControlPolicy.planRestore(minimized: windowIsMinimized(t), restoreRequested: unminimizeRestoreFlag) {
        case .failure(let error):
            try failPolicy("Dock-minimized windows stay refused unless --unminimize-restore is set",
                           code: 4, policy: error.rawValue)
        case .success(let plan):
            scrollRestore = plan
        }
        if scrollRestore.needsRestore { try setWindowMinimized(t, false) }
        defer { if scrollRestore.reMinimizeAfter { try? setWindowMinimized(t, true) } }
        var lx = t.frame.width / 2, ly = t.frame.height / 2
        if let a = at {
            let v = try a.split(separator: ",").map { try dbl(String($0)) }
            guard v.count == 2 else { try fail("--at 格式: x,y") }
            lx = v[0]; ly = v[1]
        }
        let g = try bgGlobal(t, lx, ly)
        let sdx = try dbl(args[0]), sdy = try dbl(args[1])
        guard sdx.isFinite, sdy.isFinite, sdx >= Double(Int32.min), sdx <= Double(Int32.max),
              sdy >= Double(Int32.min), sdy <= Double(Int32.max) else { try fail("Scroll deltas must be finite 32-bit values") }
        if via != "pid" {
            if commandFocusLock != nil {
                let context = try deepAXContext("pid:\(t.pid)")
                guard let hit = try scopedScrollHit(t, g),
                      let area = deepAXNearestScrollArea(hit, context: context),
                      var r = try scopedSetScroll(area, context: context, dx: sdx, dy: sdy) else {
                    try refuseFocusScope("No settable scoped AX scrollbar at this point; no wheel event sent.")
                }
                r["at"] = ["x": Int(lx), "y": Int(ly)]
                if let axes = r["axes"] as? [String: [String: Any]] {
                    for (key, legacy) in [("vertical", "v"), ("horizontal", "h")] {
                        if let axis = axes[key], let before = axis["before"], let requested = axis["requested"], let after = axis["after"] {
                            r[legacy] = ["from": before, "to": requested, "readBack": after]
                        }
                    }
                }
                showScrollHighlight(at: g, dx: sdx, dy: sdy, clone: cursorClone(for: t))
                lastInputAt = Date(); bgOut(t, "ax-scrollbar", r); break
            }
            if var r = try bgAXScroll(t, g, dx: sdx, dy: sdy) {
                r["at"] = ["x": Int(lx), "y": Int(ly)]
                showScrollHighlight(at: g, dx: sdx, dy: sdy, clone: cursorClone(for: t))
                lastInputAt = Date(); bgOut(t, "ax-scrollbar", r); break
            }
            if via == "ax" && commandFocusLock == nil { try fail("这个位置下面没有可设置的 AX 滚动条（试 --via pid）", code: 5) }
        }
        if commandFocusLock != nil { try refuseFocusScope("该窗口未提供可写的辅助功能滚动条。专注模式不发送滚轮事件。") }
        let pointer = try PIDPointerTarget(t)
        try pointer.prepare()
        let e = CGEvent(scrollWheelEvent2Source: bgSource, units: .line, wheelCount: 2, wheel1: Int32(sdy), wheel2: Int32(sdx), wheel3: 0)
        e?.location = g
        try pointer.send(e)
        showScrollHighlight(at: g, dx: sdx, dy: sdy, clone: cursorClone(for: t))
        bgOut(t, "pid-scroll", ["at": ["x": Int(lx), "y": Int(ly)], "verified": false, "reason": "Event/action dispatched; no target state change was verified"]); break
    }
    try rejectUnknownOptions("scroll")
    try need(2, "scroll dx dy  （正 dy 向上滚，单位：行）")
    try guardGlobalInput()
    globalEventsCreated += 1
    let fdx = try dbl(args[0]), fdy = try dbl(args[1])
    guard fdx >= Double(Int32.min), fdx <= Double(Int32.max), fdy >= Double(Int32.min), fdy <= Double(Int32.max)
    else { try fail("Scroll deltas must be finite 32-bit values") }
    try post(CGEvent(scrollWheelEvent2Source: eventSource, units: .line, wheelCount: 2,
                     wheel1: Int32(fdy), wheel2: Int32(fdx), wheel3: 0))
    showScrollHighlight(at: cursorPos(), dx: fdx, dy: fdy, clone: cursorCloneForCommandTarget())
    emit("ok")
case "type", "key":
    try guardUnlocked()
    // --app "App"：目标应用（默认前台应用）。--via 选路，默认 auto：按事件流健康状态自动选择并逐条回退，输出 JSON 里的 path 是实际走的路
    let appOpt = option("--app")
    if bgMode {
        let via = (option("--via") ?? envv(cmd == "type" ? "XYZLCU_TYPE_VIA" : "XYZLCU_KEY_VIA") ?? "auto").lowercased()
        let t = try bgTarget(appHint: appOpt, titleHint: option("--window-title") ?? option("--window"))
        var typeRole: String? = nil, typeSubrole: String? = nil, typeTitle: String? = nil, typeRef: String? = nil
        var typeIndex = 1, typeContains = false
        var typeMode = BackgroundTypeTargetPolicy.Mode.insert
        if cmd == "type" || cmd == "key" {
            typeRole = option("--role"); typeSubrole = option("--subrole"); typeTitle = option("--title") ?? option("--id")
            typeRef = option("--ref")
            typeIndex = try legacyAXPositiveInt(option("--index") ?? "1", maximum: LegacyAXBudget.findNodes)
            typeContains = flag("--contains")
            if cmd == "type" {
                typeMode = BackgroundTypeTargetPolicy.mode(append: flag("--append"), replace: flag("--replace"))
            }
        }
        try rejectUnknownOptions(cmd)
        try need(1, cmd == "type" ? "type \"文字\" [--via auto|ax|pid|paste] [--role R] [--title T] [--ref N] [--append | --replace]" : "key cmd+a [--via auto|pid|menu] [--role R] [--title T] [--ref N]")
        if cmd == "type" {
            bgTypeAnchorFrame = nil
            let (route, info) = try withBackgroundWindowRestore(t) {
                try bgType(t, args.joined(separator: " "), via: via, role: typeRole, subrole: typeSubrole, title: typeTitle,
                           ref: typeRef, index: typeIndex, contains: typeContains, mode: typeMode)
            }
            KeyboardHighlight.notifyType(args.joined(separator: " "), pid: t.pid, windowFrame: t.frame, anchorFrame: bgTypeAnchorFrame)
            bgOut(t, route, info)
        } else {
            try withBackgroundWindowRestore(t) {
                if typeRole != nil || typeTitle != nil || typeRef != nil {
                    let el = try resolveBackgroundSelector(t, role: typeRole, title: typeTitle, identifier: nil,
                                                           ref: typeRef, index: typeIndex, contains: typeContains)
                    _ = try focusTextElement(el)
                }
                if via == "events" || via == "hid" {
                    try guardGlobalInput(targetPid: t.pid)
                    var keys: [[String: Any]] = []
                    for combo in args { let (k, f, _) = try parseCombo(combo); keyTargetPid = nil; try postCombo(k, f); keys.append(["key": combo, "path": "events-hid"]) }
                    KeyboardHighlight.notifyKey(args, pid: t.pid)
                    bgOut(t, "events-hid", ["keys": keys])
                } else {
                    switch BackgroundControlPolicy.admitRoute(via: via, namedSession: namedAgentSession != nil, background: true) {
                    case .failure(let error):
                        try failPolicy("key --background refused: \(error.rawValue)", code: 6, policy: error.rawValue)
                    case .success:
                        break
                    }
                    let (route, keys) = try bgKeys(t, args, via: via)
                    KeyboardHighlight.notifyKey(args, pid: t.pid)
                    bgOut(t, route, ["keys": keys, "verified": keys.allSatisfy { $0["verified"] as? Bool == true }, "verification": "See per-key AX state evidence; semantic outcome is application-defined"])
                }
            }
        }
        break
    }
    if cmd == "type" {
        let via = (option("--via") ?? envv("XYZLCU_TYPE_VIA") ?? "auto").lowercased()
        let win = option("--window")
        try rejectUnknownOptions("type")
        try need(1, "type \"文字\" [--app App] [--window 窗口标题] [--via auto|ax|events|pid|paste]")
        let r = try typeChain(appOpt, args.joined(separator: " "), via: via, window: win)
        KeyboardHighlight.notifyType(args.joined(separator: " "), pid: appOpt.flatMap { findApp($0)?.processIdentifier })
        out(r)
    } else {
        let via = (option("--via") ?? envv("XYZLCU_KEY_VIA") ?? "auto").lowercased()
        try rejectUnknownOptions("key")
        try need(1, "key cmd+shift+4 [--app App] [--via auto|events|menu|pid]")
        let r = try keyChain(appOpt, args, via: via)
        KeyboardHighlight.notifyKey(args, pid: appOpt.flatMap { findApp($0)?.processIdentifier })
        out(r)
    }
case "insert", "settext", "set-text":
    // insert：在焦点处插入（写 AXSelectedText）；settext：整体替换（写 AXValue）。都不经过键盘事件
    try guardUnlocked()
    let replaceAll = cmd != "insert"
    let via = (option("--via") ?? "auto").lowercased()
    guard ["auto", "ax", "paste", "pid", "ax-selection"].contains(via) else { try fail("--via requires auto, ax, pid, paste, ax-selection") }
    if via == "ax-selection", namedAgentSession == nil || commandFocusLock == nil || !replaceAll {
        try refuseFocusScope("ax-selection requires a named background session and whole-field replacement.")
    }
    if via == "paste" { try guardPasteScope() }
    if via == "paste" && inputPolicy.strict && !inputPolicy.permitsGlobal { try refuseGlobal("Shared pasteboard requires --allow-global in locked mode") }
    let role = option("--role"), subrole = option("--subrole"), title = option("--title") ?? option("--id"), win = option("--window")
    let idx = try legacyAXPositiveInt(option("--index") ?? "1", maximum: LegacyAXBudget.findNodes)
    let contains = flag("--contains"), ref = option("--ref")
    try rejectUnknownOptions(cmd)
    if bgMode && args.count == 1 { let t = try bgTarget(); args.insert("pid:\(t.pid)", at: 0) }
    try need(2, "\(cmd) \"App\" [--role R] [--title T|--id I] [--window 窗口标题] [--via auto|ax|paste] \"文字\"")
    let t0 = Date()
    let appName = args[0], text = args.dropFirst().joined(separator: " ")
    let (el, app) = try inputTarget(appName, role: role, subrole: subrole, title: title, window: win, index: idx, contains: contains, ref: ref)
    try guardSessionScope(bundleId: app.bundleIdentifier)
    var r: [String: Any]
    if let ref, let reference = CompactElementRef.parse(ref), reference.generation != nil {
        guard let session = commandFocusLock, replaceAll, via == "auto" || via == "ax" else {
            try refuseFocusScope("Guarded text requires a focused AX replacement.")
        }
        r = try replaceGuardedText(reference, element: el, text: text, target: bgTarget(appHint: appName), session: session)
    } else if namedAgentSession != nil, let session = commandFocusLock {
        if via == "ax-selection" {
            guard title != nil || ref != nil else {
                try refuseFocusScope("ax-selection requires an explicit field selector.")
            }
            r = try namedAXSelectionReplace(el, text: text, target: bgTarget(appHint: appName), session: session)
        } else {
            r = try namedAXWrite(el, text: text, replaceAll: replaceAll, target: bgTarget(appHint: appName), session: session)
        }
    } else {
        r = try writeText("pid:\(app.processIdentifier)", el, text, replaceAll: replaceAll, via: via)
    }
    r["pid"] = Int(app.processIdentifier); r["app"] = app.xName ?? ""; r["role"] = str(el, kAXRoleAttribute) ?? ""; r["window"] = windowTitle(of: el) ?? ""
    r["ms"] = Int(Date().timeIntervalSince(t0) * 1000)
    out(r)
    if (r["verified"] as? Bool) != true { try fail("写入后读回的内容和预期不一致（verified=false），请用 xyzlcu value 检查", code: 1) }
case "value":
    if argumentOptionIndex("--equals") != nil {
        out(try compareGuardedText(args))
        break
    }
    if args.contains("--"), let i = argumentOptionIndex("--ref"), i + 1 < args.count,
       args[i + 1].contains("@") {
        try failPolicy("Guarded value literals require --equals.", code: 4, policy: "GUARDED_COMPARISON_ARGUMENT")
    }
    // 读回元素的值（默认焦点元素），用来核对 insert / settext / type 的结果
    let role = option("--role"), subrole = option("--subrole"), title = option("--title") ?? option("--id"), win = option("--window")
    let idx = try legacyAXPositiveInt(option("--index") ?? "1", maximum: LegacyAXBudget.findNodes)
    let contains = flag("--contains"), ref = option("--ref")
    if bgMode && args.isEmpty { let t = try bgTarget(); args.insert("pid:\(t.pid)", at: 0) }
    try rejectUnknownOptions("value")
    try need(1, "value \"App\" [--role R] [--title T|--id I] [--window 窗口标题]")
    let (el, app) = try inputTarget(args[0], role: role, subrole: subrole, title: title, window: win, index: idx, contains: contains, ref: ref)
    if let ref, CompactElementRef.parse(ref)?.generation != nil {
        guard let node = observationNode(el, includeValue: false),
              node.role != "AXSecureTextField", node.sub != "AXSecureTextField" else {
            try failPolicy("Guarded value read cannot inspect a secure or unknown field.",
                           code: 4, policy: "GUARDED_FIELD_REQUIRED")
        }
    }
    var o: [String: Any] = ["pid": Int(app.processIdentifier), "app": app.xName ?? "", "role": str(el, kAXRoleAttribute) ?? "", "window": windowTitle(of: el) ?? ""]
    if ProcessInfo.processInfo.environment["XYZLCU_READ_WORKER_SESSION"] != nil {
        try checkCommandDeadline()
        guard let values = axValues(el, [kAXValueAttribute, kAXSelectedTextAttribute] as CFArray),
              legacyAXReadComplete(values) else { try fail("Isolated AX value metadata unavailable; read incomplete.", code: 5) }
        if let v = clean(values[0]) { o["value"] = (v as? String) ?? (v as? NSNumber)?.stringValue ?? "\(v)" }
        if let selected = clean(values[1]) as? String { o["selectedText"] = selected }
    } else {
        if let v = attr(el, kAXValueAttribute) { o["value"] = (v as? String) ?? (v as? NSNumber)?.stringValue ?? "\(v)" }
        if let s = attr(el, kAXSelectedTextAttribute) as? String { o["selectedText"] = s }
    }
    out(o)
case "menu":
    // 按菜单路径按下菜单项（AXPress），代替 cmd+s / cmd+w 等快捷键；每级可写多个候选：编辑|Edit>粘贴|Paste
    let inspect = flag("--inspect"), exact = flag("--exact"), shortcut = flag("--shortcut")
    if shortcut && (!inspect || exact) {
        try failPolicy("Use --shortcut only with --inspect and one key combination.", code: 4, policy: "MENU_KEY_INVALID")
    }
    if inspect && (bgMode || noLock || unminimizeRestoreFlag || allowForeground || allowGlobalInput ||
                   argumentOptionIndex("--force") != nil) {
        try failPolicy("Menu inspection requires an explicit app outside any lock, background or override mode.",
                       code: 4, policy: "MENU_INSPECTION_SCOPE")
    }
    try guardUnlocked()
    let winOpt = option("--window")
    let doActivate = flag("--activate")
    if bgMode && doActivate { try bgRefuse("menu --activate") }
    try rejectUnknownOptions("menu")
    if bgMode && args.count == 1 { let t = try bgTarget(); args.insert("pid:\(t.pid)", at: 0) }
    try need(2, "menu \"App\" \"文件>存储\" [--exact] [--inspect | --window 窗口标题 --activate]")
    if shortcut {
        guard args.count == 2, !doActivate, winOpt == nil else {
            try failPolicy("Shortcut inspection cannot activate, switch windows or take extra keys.", code: 4,
                           policy: "MENU_INSPECTION_SCOPE")
        }
        try validateMenuCombination(args[1])
        let (keycode, flags, name) = try parseCombo(args[1])
        let owner = try AXMenuOwner(name: args[0], exact: true)
        let root = AXUIElementCreateApplication(owner.pid)
        AXUIElementSetMessagingTimeout(root, 3)
        actionProducesVerification = false
        guard let resolved = try menuItemForShortcut(root, keyName: name, keycode: keycode, flags: flags,
                                                     app: owner.app, inspect: true) else {
            try failPolicy("No matching menu shortcut.", code: 4, policy: "MENU_KEY_NOT_FOUND")
        }
        let result = try resolved.inspection(args[1])
        try owner.check()
        out(result)
        break
    }
    let path = parseMenuPath(args.dropFirst().joined(separator: " "), exact: exact)
    guard LegacyAXBudget.validMenuPath(path) else { try fail("AX menu path invalid or budget exceeded; no menu press sent.", code: 4) }
    if inspect {
        guard !doActivate, winOpt == nil else {
            try failPolicy("Menu inspection cannot activate or change windows.", code: 4, policy: "MENU_INSPECTION_SCOPE")
        }
        let owner = try AXMenuOwner(name: args[0], exact: true)
        actionProducesVerification = false
        let menu = try resolveAXMenu("pid:\(owner.pid)", path, exact: exact, expected: owner, suggestTitles: false)
        out(try menu.inspection())
        break
    }
    let requested = exact ? try AXMenuOwner(name: args[0], exact: true) : nil
    if bgMode {
        let t = try bgTarget(appHint: args.first, titleHint: winOpt)
        if let requested, requested.pid != t.pid { try fail("Menu target conflicts with window.", code: 4) }
        try bgEnsureKeyWindow(t)
        args[0] = "pid:\(t.pid)"
    }
    let owner = try requested ?? AXMenuOwner(name: args[0], exact: false)
    try owner.check()
    args[0] = "pid:\(owner.pid)"
    let t0 = Date()
    let wasActive = owner.app.isActive
    var activated = false
    if doActivate && !wasActive {
        let a = owner.app
        try guardActivation(a)
        a.activate()
        // isActive 靠 KVO 更新，需要跑 run loop 才会刷新；以前台应用的 pid 为准
        for _ in 0..<20 where NSWorkspace.shared.frontmostApplication?.processIdentifier != a.processIdentifier {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        activated = NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier
    }
    var mainWin: String? = nil
    try owner.check()
    if let w = winOpt, !bgMode { mainWin = try setMainWindow(args[0], w) }
    try guardScopedMenu(path)
    let scopedMenuTarget = bgMode ? try bgTarget(appHint: args[0]) : nil
    let menuBefore = scopedMenuTarget.flatMap(bgAXFingerprint)
    let menu = try resolveAXMenu(args[0], path, exact: exact, expected: owner)
    var o = try menu.press(observe: true)
    o.merge(["pressed": menu.picked.joined(separator: ">"), "ms": Int(Date().timeIntervalSince(t0) * 1000),
             "path": "ax-menu", "route": "ax-menu", "activated": activated, "appWasActive": wasActive]) { _, new in new }
    if let t = scopedMenuTarget {
        let windowEvidence = bgAXVerification(t, before: menuBefore)
        o["windowObservation"] = windowEvidence
        if let verification = windowEvidence["verification"] { o["verification"] = verification }
    }
    if let w = mainWin { o["window"] = w }
    let h = inputHealth()
    if !h.keyboardOK { o["warning"] = "检测到卡住的事件监听（\(h.blockerNames.joined(separator: ", "))），请确认菜单动作的效果" }
    out(o)
case "cursor":
    let p = cursorPos(); out(["x": Int(p.x), "y": Int(p.y)])
case "sleep":
    try need(1, "sleep 毫秒"); try deadlineSleep(args[0]); emit("ok")
case "wait":
    if args.count == 1, Double(args[0]) != nil { try deadlineSleep(args[0]); emit("ok"); break }
    let timeout = try option("--timeout").map(dbl) ?? 5, gone = flag("--gone")
    guard timeout.isFinite && timeout >= 0 else { try fail("--timeout must be finite and nonnegative") }
    let q = try parseQuery()
    try rejectUnknownOptions("wait")
    let activity = SharedWaitActivity()
    let target = bgMode ? try bgTarget(appHint: args.first, titleHint: q.windowTitle) : nil
    coordOrigin = target?.frame.origin
    guard let name = target.map({ "pid:\($0.pid)" }) ?? args.first else { try fail("wait requires an app, --pid, or a lock") }
    let t0 = Date(); var interval = 0.02
    while true {
        try checkCommandDeadline()
        if let focus = commandFocusLock { try verifyFocusTarget(focus) }
        if let app = findApp(name) {
            let r = try axFind(name, q, in: target)
            try activity?.check()
            if gone ? r.matches.isEmpty : !r.matches.isEmpty {
                if gone { out(["gone": true, "pid": Int(app.processIdentifier), "waitedMs": Int(Date().timeIntervalSince(t0) * 1000)]) }
                else { findOutput(r, all: q.all, t0: t0, extra: ["waitedMs": Int(Date().timeIntervalSince(t0) * 1000)]) }
                break
            }
        } else if gone {
            if ProcessInfo.processInfo.environment["XYZLCU_READ_WORKER_SESSION"] != nil {
                try fail("Isolated AX wait target unavailable; absence unproven.", code: 5)
            }
            try activity?.check()
            out(["gone": true, "waitedMs": Int(Date().timeIntervalSince(t0) * 1000)]); break
        }
        if Date().timeIntervalSince(t0) >= timeout { try fail("等待超时（\(timeout) 秒）", code: 4) }
        try waitForTask(Int(interval * 1_000), activity: activity)
        interval = min(interval * 1.5, 0.25)
    }
case "find":
    let t0 = Date()
    let ocrFind = flag("--ocr")
    let q = try parseQuery()
    let target = bgMode ? try bgTarget(appHint: args.first, titleHint: q.windowTitle) : nil
    coordOrigin = target?.frame.origin
    let r = try axFind(target.map { "pid:\($0.pid)" } ?? args.first, q, in: target)
    if r.matches.isEmpty {
        if ocrFind, let query = q.title, !query.isEmpty {
            let (hit, ocrTarget) = try ocrFallbackHit(query: query, contains: q.contains, appHint: args.first)
            coordOrigin = ocrTarget.frame.origin
            out([
                "ok": true, "route": "ocr", "app": ocrTarget.appName, "pid": Int(ocrTarget.pid),
                "text": hit.text, "confidence": hit.confidence,
                "frame": ["x": Int(hit.window.x), "y": Int(hit.window.y), "w": Int(hit.window.w), "h": Int(hit.window.h)],
                "center": ["x": Int(hit.window.centerX), "y": Int(hit.window.centerY)],
                "global": hit.global.object, "coords": "window",
                "ms": Int(Date().timeIntervalSince(t0) * 1000),
            ])
            break
        }
        try fail("找不到元素（搜索了 \(r.visited) 个节点）", code: 4)
    }
    findOutput(r, all: q.all, t0: t0)
case "click-el":
    let t0 = Date()
    try guardUnlocked()
    let forceClick = flag("--click"), right = flag("--right"), double = flag("--double")
    if let ref = option("--ref") {
        let checked = try resolveCheckedCompactRef(ref, requireEnabled: true)
        let i = checked.0.index
        let el = checked.1
        if let a = args.first {
            guard let app = findApp(a) else { try fail("Cannot find reference target app: \(a)", code: 4) }
            guard app.processIdentifier == axRefsPid else { try fail("AX reference belongs to another pid; refresh ax --compact", code: 4) }
        }
        if bgMode {
            let t = try bgTarget(appHint: args.first)
            guard axRefsPid == t.pid, sameWindow(el, t) else { try fail("AX reference is outside the locked window; refresh ax --compact", code: 4) }
        }
        guard let n = observationNode(el, includeValue: checked.0.generation == nil), n.role != "?" else { try fail("编号 \(ref) 的控件已经不在了，重新 ax --compact", code: 4) }
        var how = "AXPress"
        var refClickedViaMouse = false
        if checked.0.generation != nil {
            guard let session = commandFocusLock, !right, !double, !forceClick else {
                try refuseFocusScope("Guarded press requires the original focused AX control.")
            }
            how = try pressGuardedReference(checked.0, element: el, target: bgTarget(appHint: args.first), session: session)
        } else if let session = commandFocusLock {
            how = try focusClickElement(el, target: bgTarget(appHint: args.first), session: session,
                                       right: right, double: double, mouseRequired: forceClick)
        } else if try forceClick || right || double || !performOptionalAXAction(kAXPressAction, on: el) {
            guard let f = n.frame else { try fail("元素没有位置信息，无法点击") }
            let c = CGPoint(x: f["x"]! + f["w"]! / 2, y: f["y"]! + f["h"]! / 2)
            if bgMode { let t = try bgTarget(); try pidMouse(t, c, right: right, double: double); how = "pid-mouse" }
            else { try guardGlobalInput(targetPid: axRefsPid); try click(c, right: right, double: double, clone: cursorClone(forPid: axRefsPid)); how = "click"; refClickedViaMouse = true }
        }
        if !refClickedViaMouse, let f = n.frame {
            let c = CGPoint(x: f["x"]! + f["w"]! / 2, y: f["y"]! + f["h"]! / 2)
            let clone = bgMode ? ((try? bgTarget()).map(cursorClone(for:)) ?? cursorClone(forPid: axRefsPid)) : cursorClone(forPid: axRefsPid)
            showCursorHighlight(.click, from: c, to: c, ripple: true,
                                button: CursorHighlightPolicy.button(right: right),
                                clicks: CursorHighlightPolicy.clickCount(double: double),
                                clone: clone)
        }
        if bgMode {
            let t = try bgTarget(); coordOrigin = t.frame.origin
            var extra: [String: Any] = ["ref": i, "role": n.role, "title": n.texts.compactMap { $0 }.first.map { short($0) } ?? ""]
            if let f = n.frame { extra["frame"] = relFrame(f) }
            bgOut(t, how == "AXPress" ? "ax-press" : how, extra); break
        }
        var o: [String: Any] = ["ref": i, "role": n.role, "title": n.texts.compactMap { $0 }.first.map { short($0) } ?? "", "action": how, "pid": Int(axRefsPid),
                                "ms": Int(Date().timeIntervalSince(t0) * 1000)]
        if let f = n.frame { o["frame"] = f }
        out(o); break
    }
    var q = try parseQuery(); q.all = false
    var appArg = args.first
    var bgT: BGTarget? = nil
    if bgMode {
        let t = try bgTarget(appHint: args.first, titleHint: q.windowTitle)
        guard let w = t.axWin else { try fail("对不上锁定窗口的辅助功能元素", code: 4) }
        q.winEl = w; q.windowTitle = nil; appArg = "pid:\(t.pid)"; bgT = t
    }
    let r = try axFind(appArg, q, in: bgT)
    guard let el = r.els.first else { try fail("找不到元素（搜索了 \(r.visited) 个节点）", code: 4) }
    if let t = bgT, !sameWindow(el, t) { try fail("AX target is outside the locked process/window", code: 4) }
    var how = "AXPress"
    var elClickedViaMouse = false
    if let session = commandFocusLock {
        guard let target = bgT else { try refuseFocusScope("无法核对目标窗口。") }
        how = try focusClickElement(el, target: target, session: session, right: right, double: double, mouseRequired: forceClick)
    } else if try forceClick || right || double || !performOptionalAXAction(kAXPressAction, on: el) {
        guard let c = r.matches[0]["center"] as? [String: Int] else { try fail("元素没有位置信息，无法点击") }
        if let t = bgT { try pidMouse(t, CGPoint(x: c["x"]!, y: c["y"]!), right: right, double: double); how = "pid-mouse" }
        else { try guardGlobalInput(targetPid: r.app.processIdentifier); try click(CGPoint(x: c["x"]!, y: c["y"]!), right: right, double: double, clone: cursorClone(for: r.app)); how = "click"; elClickedViaMouse = true }
    }
    if !elClickedViaMouse, let c = r.matches[0]["center"] as? [String: Int] {
        let pt = CGPoint(x: c["x"]!, y: c["y"]!)
        let clone = bgT.map(cursorClone(for:)) ?? cursorClone(for: r.app)
        showCursorHighlight(.click, from: pt, to: pt, ripple: true,
                            button: CursorHighlightPolicy.button(right: right),
                            clicks: CursorHighlightPolicy.clickCount(double: double),
                            clone: clone)
    }
    if let t = bgT {
        coordOrigin = t.frame.origin
        var m = r.matches[0]
        if let f = m["frame"] as? [String: Int] { m["frame"] = relFrame(f) }
        if let c = m["center"] as? [String: Int] { let (x, y) = relPoint(c["x"]!, c["y"]!); m["center"] = ["x": x, "y": y] }
        bgOut(t, how == "AXPress" ? "ax-press" : how, m.merging(["visited": r.visited]) { a, _ in a }); break
    }
    findOutput(r, all: false, t0: t0, extra: ["action": how, "route": how == "AXPress" ? "ax-press" : "events-hid"])
case "apps":
    drainRunLoop()
    let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    out(appEntries().filter { $0.regular }.map { appInfo($0, front: front ?? -1) })
case "open":
    try need(1, "open \"App\"")
    try rejectUnknownOptions("open")
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-a", args[0]]
    try guardActivation(findApp(args[0]))
    try? p.run(); p.waitUntilExit()
    if p.terminationStatus != 0 { try fail("打开失败: \(args[0])") }; out(["ok": true, "route": "open-foreground"])
case "activate":
    try need(1, "activate \"App\"")
    guard let a = findApp(args[0]) else { try fail("没在运行: \(args[0])，可先 xyzlcu open") }
    try rejectUnknownOptions("activate")
    try guardActivation(a)
    a.unhide(); try guardActivation(a); a.activate(options: [.activateAllWindows]); out(["ok": true, "route": "activate-foreground"])
case "hide":
    try need(1, "hide \"App\"")
    guard let a = findApp(args[0]) else { try fail("没在运行: \(args[0])") }
    try guardOngoingAgentMutation()
    try guardSessionScope(bundleId: a.bundleIdentifier)
    try guardPointerFree()
    try checkCommandDeadline()
    a.hide(); out(["ok": true, "route": "hide-app"])
case "displays":
    out(activeDisplays().enumerated().map { (i, d) -> [String: Any] in
        let b = CGDisplayBounds(d)
        return ["index": i + 1, "id": Int(d), "main": d == CGMainDisplayID(), "x": Int(b.origin.x), "y": Int(b.origin.y),
                "w": Int(b.width), "h": Int(b.height), "pixelWidth": CGDisplayCopyDisplayMode(d)?.pixelWidth ?? 0, "pixelHeight": CGDisplayCopyDisplayMode(d)?.pixelHeight ?? 0]
    })
case "movewin":
    let wOpt = try option("--w").map(dbl), hOpt = try option("--h").map(dbl), titleOpt = option("--title")
    try need(3, "movewin \"App\" x y [--w W --h H] [--title 窗口标题]")
    try rejectUnknownOptions("movewin")
    guard args.count == 3, !args[0].isEmpty,
          titleOpt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true else {
        try failPolicy("Invalid movewin arguments or ambiguous title.", code: 1, policy: "ARGUMENT_ERROR")
    }
    try moveWindow(args[0], x: dbl(args[1]), y: dbl(args[2]), width: wOpt, height: hOpt, title: titleOpt)
case "windows":
    let all = flag("--all")
    _ = flag("--json")  // Ordinary window lists are always JSON.
    let app = option("--app")
    guard app == nil || commandTargetPid == nil else { try fail("windows: choose --app or --pid") }
    try rejectUnknownOptions("windows")
    guard args.isEmpty else { try fail("Usage: windows [--app NAME | --pid PID] [--all]") }
    let owner = try app.map(exactApplicationPID) ?? commandTargetPid
    let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
    let rows: [[String: Any]] = list.compactMap { w in
        let pid = w[kCGWindowOwnerPID as String] as? Int ?? 0
        if let owner, pid != Int(owner) { return nil }
        let layer = w[kCGWindowLayer as String] as? Int ?? 0
        if !all && layer != 0 { return nil }
        let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
        return ["owner": w[kCGWindowOwnerName as String] as? String ?? "", "pid": pid,
                "title": w[kCGWindowName as String] as? String ?? "", "id": w[kCGWindowNumber as String] as? Int ?? 0, "layer": layer,
                "x": b["X"] ?? 0, "y": b["Y"] ?? 0, "w": b["Width"] ?? 0, "h": b["Height"] ?? 0]
    }
    out(rows)
case "ax":
    let withText = flag("--text"), withMenu = flag("--menu")
    let explicitCompact = flag("--compact") || flag("-c")
    let rawMax = option("--max")
    let compact = explicitCompact || withText || rawMax != nil
    let maxItems = try rawMax.map { raw -> Int in
        guard let value = Int(raw), (1...5000).contains(value) else { try fail("AX max must be 1...5000.", code: 4) }
        return value
    } ?? 300
    let rawDepth = option("--depth")
    let depth = try rawDepth.map { raw -> Int in
        guard let depth = Int(raw), (0...LegacyAXBudget.dumpDepth).contains(depth) else {
            try fail("AX depth must be 0...64.", code: 4)
        }
        return depth
    } ?? (compact ? 30 : 12)
    let focus = (option("--focus") ?? "content").lowercased()
    guard ["content", "window", "web"].contains(focus) else { try fail("--focus 只能是 content（默认：网页 / 内容区先列）、window（按窗口原顺序）、web（只列网页）") }
    try rejectUnknownOptions("ax")
    guard args.count <= 1, !(focus == "web" && withMenu) else { try fail("ax expects one app and a single scope.", code: 4) }
    var appArg = args.first
    var bgT: BGTarget? = nil
    if bgMode { let t = try bgTarget(appHint: args.first); bgT = t; appArg = "pid:\(t.pid)"; coordOrigin = t.frame.origin }
    let (root, app) = try axRoot(appArg)
    let win: AXUIElement?
    if let t = bgT {
        guard let w = t.axWin else { try fail("对不上锁定窗口的辅助功能元素", code: 4) }
        win = w
    } else { win = axElement(attr(root, kAXFocusedWindowAttribute)) ?? axElement(attr(root, kAXMainWindowAttribute)) }
    if compact {
        // 只列可操作的控件：[编号] 角色 "标题" ="值" @中心x,y（全局点坐标；锁定模式下相对窗口）
        resetCompactRefs(pid: app.processIdentifier)
        lastObservationBaseline = nil
        let w0 = win ?? root
        let discovery: (roots: [AXUIElement], partial: Bool) = (focus == "window" || win == nil)
            ? ([], false) : contentRoots(w0, webOnly: focus == "web")
        let content = discovery.roots
        if focus == "web" && content.isEmpty {
            try fail(discovery.partial ? "网页区域搜索不完整，不能确认是否存在 AXWebArea" : "这个窗口里没有网页区域（AXWebArea）", code: 4)
        }
        var roots = content + (focus == "web" ? [] : [w0])
        if withMenu && bgT == nil, let mb = axElement(attr(root, kAXMenuBarAttribute)) { roots.append(mb) }
        let r = try compactDump(roots, maxDepth: depth, maxItems: maxItems, withText: withText, skip: content, windowID: win.flatMap(axWindowId).map(Int.init))
        compactObservationIncomplete = discovery.partial || r.partial || r.truncated
        let wt = win.flatMap { str($0, kAXTitleAttribute) } ?? ""
        let cdesc = content.isEmpty ? "" : " content-first=\(content.compactMap { str($0, kAXRoleAttribute) }.joined(separator: ","))"
        let bdesc = bgT.map { " route=ax background coords=window origin=\(Int($0.frame.minX)),\(Int($0.frame.minY))" } ?? ""
        let appName = app.xName ?? "?"
        let quotedName = ObservationText.quoted(appName, limit: 120)
        let displayName = quotedName.dropFirst().dropLast() == appName && !appName.contains(" pid=") ? appName : quotedName
        emit("# \(displayName) pid=\(app.processIdentifier) window=\(ObservationText.quoted(wt, limit: 256)) \(r.lines.count) controls (click-el --ref N)\(cdesc)\(bdesc)")
        r.lines.forEach { emit($0) }
        if discovery.partial || r.partial { emit("# AX observation resourcePartial=true; bounded or unavailable children; not exhaustive") }
        if r.lines.count >= maxItems { emit("# 只列了前 \(maxItems) 个（--max 调整）") }
        if !daemonMode { emit("# 注意：没有守护进程，编号不会保留，--ref 用不了") }
        break
    }
    emit("# \(app.xName ?? "?") pid=\(app.processIdentifier)")
    if focus == "web" {
        let discovery = contentRoots(win ?? root, webOnly: true)
        guard !discovery.partial, !discovery.roots.isEmpty else {
            try failPolicy("No complete web root available.", code: 4, policy: "WEB_ROOT_UNAVAILABLE")
        }
        dump(discovery.roots.map { ($0, depth) })
        break
    }
    var roots = [(win ?? root, depth)]
    if withMenu && bgT == nil, let mb = axElement(attr(root, kAXMenuBarAttribute)) { roots.append((mb, 3)) }
    dump(roots)
case "__ax-press":
    guard !daemonMode && !inBatch && ProcessInfo.processInfo.environment["XYZLCU_AX_PRESS_WORKER"] == "1" else {
        try fail("Private AX worker is only available to an asynchronous press child", code: 4)
    }
    try guardUnlocked()
    // Private standalone worker: validate the resolved identity before a potentially
    // blocking native menu action. No activation, event fallback, or daemon sockets.
    let workerWindowId = option("--worker-window-id").flatMap(UInt32.init)
    let workerSession = ProcessInfo.processInfo.environment["XYZLCU_AX_WORKER_FOCUS"]
    guard workerSession == commandFocusLock?.focusSession else { try refuseFocusScope("异步操作的专注会话已经改变。") }
    if let expected = commandFocusLock {
        guard commandTargetPid == expected.pid, workerWindowId == expected.windowId else { try refuseFocusScope("异步操作与专注窗口不匹配。") }
        if namedAgentSession != nil { namedMutationPID = expected.pid }
        try verifyInheritedPressLocks(expected)
    }
    var receipt = try commandFocusLock.map { try AXWorkerReceipt.forWorker(session: $0) }
    do {
    let path = option("--path") ?? "", role = option("--role") ?? "", expectedLabel = option("--label") ?? ""
    let (root, _) = try axRoot(nil)
    let el = try resolveBoundedAsyncAXPath(root: root, encoded: path)
    guard str(el, kAXRoleAttribute) == role, label(el) == expectedLabel else { try fail("Asynchronous AX target changed; action refused", code: 4) }
    var workerTarget: BGTarget?
    if let wid = workerWindowId {
        if let current = readLock(), current.windowId != wid || current.pid != commandTargetPid {
            try fail("Lock changed before asynchronous AX action", code: 4)
        }
        guard let info = cgWindowInfo(wid), let pid = commandTargetPid,
              info[kCGWindowOwnerPID as String] as? Int == Int(pid) else { try fail("Asynchronous target window disappeared", code: 4) }
        let target = BGTarget(pid: pid, app: nil, appName: "", windowId: wid, frame: cgBounds(info),
                              title: "", locked: true, exactAXWindow: commandFocusLock != nil)
        guard sameWindow(el, target) else { try fail("Asynchronous AX target is outside its original window", code: 4) }
        workerTarget = target
        if let expected = commandFocusLock {
            guard target.axWin.flatMap(axWindowId) == wid else { try refuseFocusScope("无法核对异步辅助功能窗口。") }
            try verifyFocusTarget(expected)
        }
    }
    try guardLockFailure()
    if let expected = commandFocusLock { try verifyFocusTarget(expected) }
    if namedAgentSession != nil {
        guard let expected = commandFocusLock, let target = workerTarget else {
            try refuseFocusScope("Named asynchronous press requires its original scoped window.")
        }
        try requireScopedPressCapability(el, target: target, session: expected)
    } else {
        guard (attr(el, kAXEnabledAttribute) as? NSNumber)?.boolValue != false,
              axActions(el).contains(kAXPressAction) else {
            try refuseFocusScope("Asynchronous AX target has no enabled press action.")
        }
    }
    // Apple applies this setting only to this AX object. Set it on the
    // actual element used by PerformAction, not an equal app/root object.
    if let milliseconds = receipt?.messageTimeoutMs {
        guard let seconds = AXMessageTimeout.seconds(milliseconds) else {
            try fail("Invalid persisted AX messaging timeout.", code: 4)
        }
        let configured = AXUIElementSetMessagingTimeout(el, seconds)
        guard configured == .success else {
            try fail("AX messaging timeout configuration failed: \(configured.rawValue). No press sent.", code: 5)
        }
    }
    if let expected = commandFocusLock {
        try verifyFocusTarget(expected)
        if namedAgentSession != nil, let target = workerTarget {
            try requireScopedPressCapability(el, target: target, session: expected)
        }
    }
    try checkCommandDeadline()
    try receipt?.transition(to: .invoking, pid: getpid())
    let begin = ProcessInfo.processInfo.systemUptime
    let result = try deadlineAXPerform(el, kAXPressAction as CFString)
    let elapsed = max(0, ProcessInfo.processInfo.systemUptime - begin) * 1000
    try receipt?.transition(to: result == .success ? .axReturned : .providerError, status: result.rawValue, providerElapsedMs: elapsed)
    guard result == .success else { try fail("AXPress failed: \(result.rawValue)", code: 5) }
    } catch {
        if receipt?.phase == .prepared { try receipt?.transition(to: .refusedBeforeInvocation, pid: getpid()) }
        throw error
    }
case "press":
    try guardUnlocked()
    let list = flag("--list"), asynchronous = flag("--async")
    let rawMessageTimeout = option("--ax-timeout-ms")
    let messageTimeoutMs = rawMessageTimeout.flatMap(Int.init)
    if rawMessageTimeout != nil {
        guard asynchronous, !list, commandFocusLock != nil, let messageTimeoutMs,
              AXMessageTimeout.valid(messageTimeoutMs) else {
            try fail("--ax-timeout-ms requires explicit --async, focused window and integer 250...10000; not valid with --list.", code: 4)
        }
    }
    let query = try deepAXParseQuery()
    try rejectUnknownOptions("press")
    if !bgMode { try need(1, "press \"App\" [\"title substring\"] [--role R] [--nth N] [--list] [--async]") }
    if query.role == nil && query.title == nil && !list { try fail("press requires --role or a title substring (or --list)") }
    let context = try deepAXContext(args.first, window: query.window)
    let result = try commandFocusLock != nil
        ? boundedScopedPressSearch(context, query, list: list)
        : deepAXSearch(context, query, pressableOnly: true, matchLimit: list ? nil : query.nth)
    if list {
        var rows = result.rows
        if let session = commandFocusLock, let target = context.background {
            // Preserve existing ordinals/fields; capability evidence is additive
            // and cannot convert a role match to permission to press.
            for index in rows.indices {
                let sample = try checkedScopedPressCapability(result.els[index], target: target, session: session)
                rows[index]["pressCapability"] = pressCapabilityFields(sample)
            }
        }
        out(["app": context.app.xName ?? "", "pid": Int(context.app.processIdentifier), "candidates": rows, "count": rows.count, "visited": result.visited]); break
    }
    guard result.els.indices.contains(query.nth - 1) else { try fail("No AX press candidate at index \(query.nth) (\(result.els.count) matches)", code: 4) }
    let el = result.els[query.nth - 1], role = str(el, kAXRoleAttribute) ?? ""
    if namedAgentSession != nil {
        guard let session = commandFocusLock, let target = context.background else {
            try refuseFocusScope("Named press requires its original scoped window.")
        }
        try requireScopedPressCapability(el, target: target, session: session)
    }
    let pressBefore = context.background.flatMap(bgAXFingerprint)
    if namedAgentSession != nil, let session = commandFocusLock, let target = context.background {
        try requireScopedPressCapability(el, target: target, session: session)
    }
    let route = try deepAXPress(context, query, el: el, asynchronous: asynchronous || ["AXPopUpButton", "AXMenuButton"].contains(role), messageTimeoutMs: messageTimeoutMs)
    var row = result.rows[query.nth - 1]
    row["app"] = context.app.xName ?? ""; row["pid"] = Int(context.app.processIdentifier)
    row["route"] = route; row["action"] = "AXPress"; row["async"] = route == "ax-press-async"; row["verified"] = false; row["reason"] = route == "ax-press-async" ? "Asynchronous AX worker dispatched; completion and later contention are not observed by this result" : "AXPress dispatched; no target state change was verified"
    if route == "ax-press-async", let task = latestDispatchedAXTask {
        row["taskId"] = task.uuidString
        row["completionQuery"] = "worker-status " + task.uuidString
        if let messageTimeoutMs { row["messageTimeoutMs"] = messageTimeoutMs }
    }
    if let t = context.background {
        if route != "ax-press-async" { row.merge(bgAXVerification(t, before: pressBefore)) { _, new in new } }
        bgOut(t, route, row)
    } else { out(row) }
case "range-control":
    guard let session = commandFocusLock, let id = option("--range-id") else {
        try refuseFocusScope("range-control requires focused window and exact --range-id.")
    }
    let old = option("--expected-value"), new = option("--set-value")
    guard (old == nil) == (new == nil),
          old == nil || Double(old ?? "").map({ $0.isFinite }) == true,
          new == nil || Double(new ?? "").map({ $0.isFinite }) == true else {
        try fail("Range mutation requires two finite numeric expected/set values.", code: 4)
    }
    try rejectUnknownOptions("range-control")
    guard args.isEmpty else { try fail("range-control accepts no positional arguments.", code: 4) }
    let target = try bgTarget()
    bgOut(target, "ax-scoped-range", try scopedRangeControl(target: target, session: session, identifier: id,
        expected: old.flatMap(Double.init), desired: new.flatMap(Double.init)))
case "web-choice":
    guard let session = commandFocusLock, let group = option("--web-group"), let item = option("--item"),
          let before = option("--before-title"), let after = option("--after-title") else {
        try refuseFocusScope("web-choice requires focused window, --web-group, --item, --before-title and --after-title.")
    }
    try rejectUnknownOptions("web-choice")
    guard args.isEmpty else { try fail("web-choice accepts no positional arguments.", code: 4) }
    let target = try bgTarget()
    bgOut(target, "ax-scoped-web-choice", try scopedWebChoice(target: target, session: session, group: group,
        item: item, before: before, after: after))
case "table-rows":
    guard let session = commandFocusLock, let id = option("--table-id") else {
        try refuseFocusScope("table-rows requires a focused window and exact --table-id.")
    }
    let rawOffset = option("--row-offset"), rawLimit = option("--row-limit")
    let rawIndex = option("--select-index"), expected = option("--expected-cell")
    let rawFraction = option("--scroll-fraction")
    guard let offset = Int(rawOffset ?? "0"), let limit = Int(rawLimit ?? "20"),
          offset >= 0, (1...MCPInputContract.maximumPageSize).contains(limit),
          (rawIndex == nil) == (expected == nil),
          rawIndex == nil || Int(rawIndex ?? "").map({ $0 >= 0 }) == true,
          rawFraction == nil || Double(rawFraction ?? "").map({ $0.isFinite && (0...1).contains($0) }) == true,
          rawIndex == nil || rawFraction == nil,
          (rawIndex == nil && rawFraction == nil) || (rawOffset == nil && rawLimit == nil) else {
        try fail("Invalid table page or selection arguments.", code: 4)
    }
    try rejectUnknownOptions("table-rows")
    guard args.isEmpty else { try fail("table-rows accepts no positional arguments.", code: 4) }
    let target = try bgTarget()
    bgOut(target, "ax-scoped-table", try scopedTableRows(target: target, session: session, identifier: id,
        offset: offset, limit: limit, selectIndex: rawIndex.flatMap(Int.init), expected: expected, scrollFraction: rawFraction.flatMap(Double.init)))
case "file-panel":
    let location = option("--location"), filename = option("--filename"),
        selectPath = option("--select-path"), rowSelectPath = option("--row-select-path"), expandPath = option("--expand-path"), confirmPath = option("--confirm-path"), openPath = option("--open-path")
    let cancelPanel = flag("--cancel")
    try rejectUnknownOptions("file-panel")
    guard let session = commandFocusLock, args.count <= 1,
          [location, filename, selectPath, rowSelectPath, expandPath, confirmPath, openPath].compactMap({ $0 }).count + (cancelPanel ? 1 : 0) <= 1 else {
        try refuseFocusScope("file-panel requires the bound document and at most one action.")
    }
    let target = try bgTarget(appHint: args.first)
    bgOut(target, "ax-attached-file-panel", try scopedFilePanel(target: target, session: session,
        location: location, filename: filename, selectPath: selectPath, rowSelectPath: rowSelectPath, expandPath: expandPath, cancel: cancelPanel, confirmPath: confirmPath, openPath: openPath))
case "select":
    try guardUnlocked()
    guard let popup = option("--popup"), let item = option("--item") else { try fail("select requires --popup and --item") }
    let timeout = try option("--timeout").map(dbl) ?? 5
    guard timeout.isFinite && timeout >= 0 else { try fail("--timeout must be finite and nonnegative") }
    var query = try deepAXParseQuery(); query.title = popup
    try rejectUnknownOptions("select")
    if !bgMode { try need(1, "select \"App\" --popup \"title\" --item \"menu text\" [--nth N] [--timeout 5]") }
    let context = try deepAXContext(args.first, window: query.window)
    let popupRoles: Set<String> = ["AXPopUpButton", "AXMenuButton", "AXComboBox"]
    let candidates = try commandFocusLock != nil
        ? boundedScopedPressSearch(context, query, list: false, allowedRoles: popupRoles)
        : deepAXSearch(context, query, pressableOnly: true)
    let popupCandidates = Array(zip(candidates.els, candidates.rows)).filter { popupRoles.contains(str($0.0, kAXRoleAttribute) ?? "") }
    guard popupCandidates.indices.contains(query.nth - 1) else { try fail("Cannot find popup: \(popup)", code: 4) }
    let selected = popupCandidates[query.nth - 1]
    if let session = commandFocusLock, let target = context.background {
        let result = try selectScopedNativePopup(context: context, popup: selected.0,
            popupName: popup, item: item, timeout: timeout, target: target, session: session)
        bgOut(target, "ax-scoped-popup-menu", result)
        break
    }
    let popupBefore = axStringValue(selected.0)
    _ = try deepAXPress(context, query, el: selected.0, asynchronous: true)
    var itemQuery = DeepAXQuery(); itemQuery.role = "AXMenuItem"; itemQuery.title = item
    let start = Date()
    while true {
        let shownMenu = axElement(attr(selected.0, "AXShownMenuUIElement"))
        let popupRoots = [selected.0] + (shownMenu.map { [$0] } ?? [])
        let popupContext = DeepAXContext(root: context.root, app: context.app, roots: popupRoots, window: context.window, background: context.background)
        let result = try deepAXSearch(popupContext, itemQuery, matchLimit: 1)
        if let el = result.els.first {
            guard (attr(el, kAXEnabledAttribute) as? NSNumber)?.boolValue != false else { try fail("Popup menu item is disabled: \(item)", code: 5) }
            _ = try deepAXPress(context, itemQuery, el: el, asynchronous: false)
            var verified = false
            for _ in 0..<20 {
                if let value = axStringValue(selected.0), value != popupBefore, value.localizedCaseInsensitiveContains(item) { verified = true; break }
                sleepMs(10)
            }
            var output: [String: Any] = ["app": context.app.xName ?? "", "pid": Int(context.app.processIdentifier), "popup": popup, "item": item,
                 "route": "ax-popup-menu", "action": "AXPress", "verified": verified, "ms": Int(Date().timeIntervalSince(start) * 1000)]
            if !verified { output["reason"] = "Popup item AXPress succeeded, but a matching popup value change could not be verified" }
            out(output); break
        }
        if Date().timeIntervalSince(start) >= timeout { try fail("Timed out waiting for popup menu item: \(item)", code: 4) }
        sleepMs(50)
    }
case "scroll-to":
    try guardUnlocked()
    let timeout = try option("--timeout").map(dbl) ?? 8
    guard timeout.isFinite && timeout >= 0 else { try fail("--timeout must be finite and nonnegative") }
    let query = try deepAXParseQuery()
    try rejectUnknownOptions("scroll-to")
    if !bgMode { try need(1, "scroll-to \"App\" --role R --title T [--nth N] [--timeout 8]") }
    guard query.role != nil || query.title != nil else { try fail("scroll-to requires --role or --title") }
    let context = try deepAXContext(args.first, window: query.window), start = Date()
    var step = 0, lastRoute = "ax-scroll-to-visible"
    while true {
        try checkCommandDeadline()
        if let expected = commandFocusLock { try verifyFocusTarget(expected) }
        let result = try commandFocusLock != nil
            ? boundedScopedPressSearch(context, query, list: false, pressableOnly: false, operation: "Scoped scroll-to")
            : deepAXSearch(context, query, matchLimit: query.nth)
        var nearestArea: AXUIElement? = nil
        var scrollDirection = -1.0
        if result.els.indices.contains(query.nth - 1) {
            let el = result.els[query.nth - 1]
            nearestArea = deepAXNearestScrollArea(el, context: context)
            if let area = nearestArea, let af = frame(area), let ef = frame(el), ef["y", default: 0] < af["y", default: 0] { scrollDirection = 1 }
            if let session = commandFocusLock {
                try verifyFocusTarget(session)
                guard let target = context.background, sameWindow(el, target) else { try refuseFocusScope("Scroll target is outside the selected window.") }
            }
            if commandFocusLock != nil, deepAXVisible(el, context: context) {
                var row = result.rows[query.nth - 1]
                row["pid"] = Int(context.app.processIdentifier); row["route"] = "ax-already-visible"
                row["visible"] = true; row["verified"] = true; row["steps"] = step
                if let f = frame(el) { row["frame"] = relFrame(f) }
                out(row); break
            }
            let action: AXError
            if let session = commandFocusLock {
                // Avoid dispatching an unadvertised action. Only a successful
                // capability read can establish its explicit absence.
                var names: CFArray?
                let capabilityStatus = AXUIElementCopyActionNames(el, &names)
                guard capabilityStatus == .success, let supported = names as? [String] else {
                    try fail("Cannot prove scoped scroll-to action capability; inspect before retrying.", code: 5)
                }
                if supported.contains("AXScrollToVisible") {
                    try verifyFocusTarget(session)
                    try guardLockFailure()
                    guard let target = context.background, sameWindow(el, target) else {
                        try refuseFocusScope("Scroll target left the selected window.")
                    }
                    action = try deadlineAXPerform(el, "AXScrollToVisible" as CFString)
                } else { action = .actionUnsupported }
            } else { action = try deadlineAXPerform(el, "AXScrollToVisible" as CFString) }
            if commandFocusLock != nil, action != .success, action != .actionUnsupported, action != .notImplemented {
                try fail("Scoped AXScrollToVisible returned \(action.rawValue); outcome uncertain. Inspect before retrying.", code: 5)
            }
            lastRoute = action == .success ? "ax-scroll-to-visible" : "ax-focus-scroll"
            if action != .success && namedAgentSession == nil {
                if let session = commandFocusLock {
                    try verifyFocusTarget(session)
                    guard let target = context.background, sameWindow(el, target) else { try refuseFocusScope("Scroll focus target left the window.") }
                    let status = try deadlineAXSet(el, kAXFocusedAttribute as CFString, kCFBooleanTrue)
                    guard status == .success || status == .attributeUnsupported || status == .notImplemented else {
                        try fail("Scoped focus-scroll returned \(status.rawValue); inspect before retrying.", code: 5)
                    }
                } else { _ = try deadlineAXSet(el, kAXFocusedAttribute as CFString, kCFBooleanTrue) }
            }
            sleepMs(50)
            if deepAXVisible(el, context: context) {
                var row = result.rows[query.nth - 1]; row["pid"] = Int(context.app.processIdentifier); row["route"] = lastRoute
                row["visible"] = true; row["verified"] = true; row["steps"] = step
                if let f = frame(el) { row["frame"] = context.background == nil ? f : relFrame(f) }
                out(row); break
            }
        }
        if step >= 30 || Date().timeIntervalSince(start) >= timeout { try fail("scroll-to could not reveal the AX element within the bounded search", code: 4) }
        // Virtualized web content may not exist yet. Scroll the largest content area
        // downward, then re-read the tree; AX focusing the lowest visible control is
        // a bounded fallback when no settable scrollbar is exposed.
        let areas = try deepAXScrollAreas(context).sorted { (frame($0)?["w"] ?? 0) * (frame($0)?["h"] ?? 0) > (frame($1)?["w"] ?? 0) * (frame($1)?["h"] ?? 0) }
        if let area = nearestArea ?? areas.first, (try commandFocusLock != nil
            ? scopedSetScroll(area, context: context, dx: 0, dy: scrollDirection, fraction: scrollDirection * 0.1)
            : deepAXSetScroll(area, dx: 0, dy: scrollDirection, fraction: scrollDirection * 0.1)) != nil { lastRoute = "ax-scrollbar" }
        else {
            if namedAgentSession != nil { try refuseFocusScope("No direct AX scroll route; named agents do not change keyboard focus.") }
            var focusQuery = DeepAXQuery(); focusQuery.maxNodes = 5000
            let focusContext = nearestArea.map { DeepAXContext(root: context.root, app: context.app, roots: [$0], window: context.window, background: context.background) } ?? context
            let focusResults = try commandFocusLock != nil
                ? boundedScopedPressSearch(context, focusQuery, list: true, allowedRoles: focusableRoles, operation: "Scoped scroll-to", subtree: nearestArea)
                : deepAXSearch(focusContext, focusQuery)
            let focus = focusResults.els.filter { focusableRoles.contains(str($0, kAXRoleAttribute) ?? "") && deepAXVisible($0, context: context) }
                .max { scrollDirection < 0 ? (frame($0)?["y"] ?? 0) < (frame($1)?["y"] ?? 0) : (frame($0)?["y"] ?? 0) > (frame($1)?["y"] ?? 0) }
            guard let el = focus else { try fail("No AXScrollToVisible, settable scrollbar, or focus-scroll route is available", code: 5) }
            if let session = commandFocusLock {
                try verifyFocusTarget(session)
                guard let target = context.background, sameWindow(el, target),
                      nearestArea == nil || deepAXNearestScrollArea(el, context: context).map({ CFEqual($0, nearestArea) }) == true else {
                    try refuseFocusScope("Scroll focus fallback is outside the selected area.")
                }
            }
            guard try deadlineAXSet(el, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success else { try fail("Focus-scroll failed; inspect before retrying.", code: 5) }
            lastRoute = "ax-focus-scroll"
        }
        step += 1; sleepMs(60)
    }
case "wait-text":
    let timeout = try option("--timeout").map(dbl) ?? 5, gone = flag("--gone")
    let window = option("--window") ?? option("--window-title")
    guard timeout.isFinite && timeout >= 0 else { try fail("--timeout must be finite and nonnegative") }
    try rejectUnknownOptions("wait-text")
    try need(bgMode ? 1 : 2, "wait-text \"App\" \"substring\" [--timeout seconds] [--gone]")
    let appName = args.count > 1 ? args[0] : nil
    let text = args.count > 1 ? args[1] : args[0], start = Date()
    let activity = SharedWaitActivity()
    let targetName: String
    if let name = appName { targetName = name }
    else { targetName = "pid:\(try bgTarget().pid)" }
    var query = DeepAXQuery(); query.title = text
    while true {
        try checkCommandDeadline()
        if findApp(targetName) != nil {
            let context = try deepAXContext(targetName, window: window)
            let found = try deepAXHasText(context, query)
            try checkCommandDeadline()
            try activity?.check()
            if gone != found {
                out(["app": context.app.xName ?? "", "pid": Int(context.app.processIdentifier), "text": text, "gone": gone,
                     "found": found, "route": "ax-text", "waitedMs": Int(Date().timeIntervalSince(start) * 1000)]); break
            }
        } else if gone {
            if bgMode { try fail("Bound target unavailable; text absence is unproven.", code: 5) }
            try activity?.check()
            out(["text": text, "gone": true, "found": false, "waitedMs": Int(Date().timeIntervalSince(start) * 1000)]); break
        }
        if Date().timeIntervalSince(start) >= timeout { try fail("Timed out waiting for text \(gone ? "to disappear" : "to appear"): \(text)", code: 4) }
        try waitForTask(100, activity: activity)
    }
case "taps":
    // 诊断：列出系统里的事件监听（event tap）。主动拦截型（listenOnly=false）且延迟很高的 tap 会让键盘/鼠标输入卡住或丢失
    var n: UInt32 = 0; CGGetEventTapList(0, nil, &n)
    var list = [CGEventTapInformation](repeating: CGEventTapInformation(), count: Int(n)); CGGetEventTapList(n, &list, &n)
    out(list.prefix(Int(n)).map { t -> [String: Any] in
        var buf = [CChar](repeating: 0, count: 4096); proc_pidpath(t.tappingProcess, &buf, 4096)
        return ["process": String(cString: buf), "pid": Int(t.tappingProcess), "enabled": t.enabled,
                "listenOnly": t.options == .listenOnly, "eventsMask": String(t.eventsOfInterest, radix: 16),
                "avgLatencyMs": Double(t.avgUsecLatency) / 1000, "maxLatencyMs": Double(t.maxUsecLatency) / 1000,
                "blocking": t.enabled && t.options != .listenOnly && Double(t.avgUsecLatency) / 1000 > tapThresholdMs()]
    })
case "record":
    // 只监听地录制键鼠事件到 JSON Lines 文件。不拦截、不修改输入；锁屏或安全输入（密码框）时不记录按键
    if screenLocked() { try fail("屏幕已锁定，拒绝录制", code: 3) }
    let dur = try option("--duration").map(dbl) ?? 60
    let moves = !flag("--no-moves")
    let outPath = try pathOption("--out", "-o") ?? args.first ?? (NSHomeDirectory() + "/.xyzlcu/recordings/rec-\(Int(Date().timeIntervalSince1970)).jsonl")
    if outPath.hasPrefix("-") { try fail("record: 未知选项 \(outPath)（输出路径用 --out / -o）") }
    try rejectUnknownOptions("record")
    guard Int(exactly: dur.rounded(.towardZero)) != nil else { try fail("Invalid recording duration.", code: 4) }
    try recordSession(outPath: outPath, duration: max(0.5, dur), moves: moves)
case "replay":
    try guardUnlocked()
    if flag("--timing") {
        let path = args.first
        try rejectUnknownOptions("replay")
        try executeLatencyReplay(path)
        break
    }
    let speed = try option("--speed").map(dbl) ?? 1
    let force = flag("--force"), noKeys = flag("--no-keys")
    try need(1, "replay 录制文件.jsonl [--speed 2] [--no-keys] [--force]  |  replay --timing [latency.jsonl]")
    try rejectUnknownOptions("replay")
    guard args.count == 1 else { try fail("replay requires exactly one recording file.", code: 4) }
    try replaySession(path: args[0], speed: speed, force: force, noKeys: noKeys)
case "__status":
    out(["running": daemonMode, "pid": Int(getpid()), "version": version, "uptimeSec": Int(Date().timeIntervalSince(startedAt)),
         "socket": socketPath(), "accessibility": axTrusted(), "screenRecording": CGPreflightScreenCaptureAccess(), "screenLocked": screenLocked(),
         "responsibleProcess": responsiblePid(getpid()).map { pathOf($0) } ?? "unknown",
         "liveStreams": liveStreams.keys.sorted(), "streamsEnabled": streamsEnabled, "prewarm": prewarmKeys.sorted(),
         "diffBaselines": prevFrames.keys.sorted(),
         "diffBaselinePixelBytes": prevFrames.values.compactMap(baselinePixelBytes).reduce(0, +),
         "diffBaselinePixelBudgetBytes": ScreenshotBaselineBudget.maximumBytes,
         "speed": (SpeedProfile.resolve(cli: nil, inherited: nil, env: envv("XYZLCU_SPEED"), ui: agentControlUISpeed()) ?? .normal).rawValue,
         "profiles": SpeedProfile.allCases.map(\.rawValue),
         "liveStream": continuousLiveCapture != nil,
         "protocol": 2])
case "ocr":
    try executeOCRCommand()
case "dom":
    try executeDOMCommand()
case "mobile":
    try executeMobileCommand()
case "guide-mode":
    try executeGuideModeCommand(args)
case "loop-reset":
    try executeLoopResetCommand()
case "batch", "run":
    try fail("batch/run 不能嵌套")
case "serve":
    try fail("serve 只能作为单独的命令运行")
default:
    try fail("未知命令: \(cmd)（xyzlcu help 查看用法）")
}
if outBuf == nil { fflush(stdout) }
}

/// 把脚本拆成命令：换行或不在引号内的 ; 分隔，支持 "…" '…' 和 \ 转义，# 开头为注释
func parseScript(_ text: String) -> [[String]] {
    var cmds: [[String]] = [], cur: [String] = [], tok = "", hasTok = false
    var quote: Character? = nil, escape = false, comment = false
    func endTok() { if hasTok { cur.append(tok) }; tok = ""; hasTok = false }
    func endCmd() { endTok(); if !cur.isEmpty { cmds.append(cur) }; cur = [] }
    for ch in text {
        if comment { if ch == "\n" { comment = false; endCmd() }; continue }
        if escape { tok.append(ch == "n" ? "\n" : ch); hasTok = true; escape = false; continue }
        if let q = quote {
            if ch == q { quote = nil } else if ch == "\\" && q == "\"" { escape = true } else { tok.append(ch) }
            continue
        }
        switch ch {
        case "\\": escape = true
        case "\"", "'": quote = ch; hasTok = true
        case " ", "\t": endTok()
        case "\n", ";": endCmd()
        case "#" where !hasTok && cur.isEmpty: comment = true
        default: tok.append(ch); hasTok = true
        }
    }
    endCmd()
    return cmds
}

/// batch/run 的选项：--delay N、--continue-on-error、--speed 档位、batch 的 -c/--command 内联步骤，
/// 剩下的是脚本文件（batch）或脚本文本（run）。inline 非空时 batch 不读文件和标准输入。
func batchOptions(_ rest: [String], allowInline: Bool = false) throws -> (rest: [String], delay: Int?, coe: Bool, inline: [String]) {
    var r = rest, d: Int? = nil, coe = false
    batchSpeedProfile = nil
    if let i = r.firstIndex(of: "--speed"), i < (r.firstIndex(of: "--") ?? r.endIndex) {
        guard i + 1 < r.count, let p = SpeedProfile.parse(r[i + 1]) else {
            throw XErr(msg: SpeedProfile.invalidMessage(i + 1 < r.count ? r[i + 1] : ""), code: 1, policyCode: "ARGUMENT_ERROR")
        }
        batchSpeedProfile = p; r.removeSubrange(i...i+1)
    }
    while let i = r.firstIndex(of: "--continue-on-error") { coe = true; r.remove(at: i) }
    var inline: [String] = []
    if allowInline {
        var kept: [String] = [], i = 0, literal = false
        while i < r.count {
            let a = r[i]
            if !literal && a == "--" { literal = true; kept.append(a); i += 1; continue }
            if !literal && (a == "-c" || a == "--command") {
                guard i + 1 < r.count else { throw XErr(msg: "argument error: \(a) requires a step string", code: 1, policyCode: "ARGUMENT_ERROR") }
                inline.append(r[i + 1]); i += 2; continue
            }
            if !literal && a.hasPrefix("--command=") { inline.append(String(a.dropFirst("--command=".count))); i += 1; continue }
            kept.append(a); i += 1
        }
        r = kept
        if !inline.isEmpty && !r.isEmpty {
            throw XErr(msg: "batch: -c/--command 不能和脚本文件同时使用", code: 1, policyCode: "ARGUMENT_ERROR")
        }
    }
    if let i = r.firstIndex(of: "--delay") {
        guard i + 1 < r.count, !r[i + 1].isEmpty, !r[i + 1].hasPrefix("--") else {
            throw XErr(msg: "argument error: --delay requires a non-empty value", code: 1, policyCode: "ARGUMENT_ERROR")
        }
        d = try validatedStepDelay(r[i + 1]); r.removeSubrange(i...i+1)
    }
    return (r, d, coe, inline)
}

/// 执行一次完整的命令行（单条命令或 batch/run），返回退出码。CLI 和守护进程共用
/// 会改变界面的命令执行完记一下时间：之后的截图若取常驻流的帧，会等到这之后的新帧
let readOnlyCommands: Set<String> = ["help", "-h", "--help", "version", "--version", "-v", "check", "whoami", "screenshot", "value", "cursor",
                                     "selftest", "doctor", "observe", "wait-text", "sleep", "wait", "find", "apps", "displays", "windows", "ax", "taps", "__status", "serve",
                                     "dry-run", "guide", "agent-control", "emergency-stop", "bench", "session-scope", "ocr", "guide-mode",
                                     "locate", "status"]
func markIfMutating(_ argv: [String]) { if !commandIsReadOnly(argv), argv != ["request"], argv != ["focus", "status"] { lastInputAt = Date() } }
/// Keep diagnostics useful without echoing typed documents, clipboard
/// arguments or later commands from a multi-command script.
private func batchStepName(_ argv: [String]) -> String {
    if let label = privateAXStepLabel(argv) { return label }
    guard let name = commandVerb(argv), readOnlyCommands.contains(name) || LocalPlanPolicy.actionOps.contains(name)
        || ["agent-control", "emergency-stop", "plan", "loop-reset"].contains(name) else { return "step" }
    return name
}

func runMain(_ top: [String], stdinText: () -> String, err: (String) -> Void,
             previousSharedPointer: CGPoint? = nil) -> Int32 {
    if !inMCPPointerSequence { lastAgentPostedPointer = previousSharedPointer }
    defer { if !inMCPPointerSequence { lastAgentPostedPointer = nil } }
    resetCommandReceipt()
    func inputError(_ message: String, _ code: Int32, hint: String? = nil, policyCode: String? = nil) {
        if !inputResultEmitted {
            var result: [String: Any] = ["ok": false, "error": message, "code": policyCode.map { $0 as Any } ?? Int(code),
                                       "globalEventsCreated": globalEventsCreated, "globalEventsPosted": globalEventsPosted]
            if let hint = hint { result["hint"] = hint }
            out(result)
        }
    }
    if top.isEmpty { emit(usage); return 0 }
    do {
        if top[0] == "batch" || top[0] == "run" {
            if namedAgentSession != nil { try refuseFocusScope("Named sessions require individual verified operations.") }
            inBatch = true; defer { inBatch = false; batchStepDelay = nil; batchSpeedProfile = nil }
            let (rest, d, coe, inline) = try batchOptions(Array(top.dropFirst()), allowInline: top[0] == "batch")
            batchStepDelay = d
            let text: String
            if top[0] == "run" { text = rest.joined(separator: " ") }
            else if !inline.isEmpty { text = inline.joined(separator: "\n") }
            else if let f = rest.first { guard let t = try? String(contentsOfFile: f, encoding: .utf8) else { try fail("读不到脚本: \(f)") }; text = t }
            else { text = stdinText() }
            var worst: Int32 = 0
            let batchStart = ProcessInfo.processInfo.systemUptime
            let budgetSeconds = Double(SocketExchangeBudget.timeoutMs(envv("XYZLCU_BATCH_TIMEOUT_MS"))) / 1_000
            for (n, c) in parseScript(text).enumerated() {
                resetCommandReceipt()
                if ProcessInfo.processInfo.systemUptime - batchStart >= budgetSeconds {
                    err("error: BATCH_DEADLINE_EXPIRED; no next step sent. Earlier steps may have executed.")
                    return 75
                }
                defer { markIfMutating(c) }
                do {
                    try guardTaskControl(checkPointer: false)
                    try execute(c)
                } catch let e as XErr {
                    err("error: 第 \(n + 1) 步（\(batchStepName(c))）: \(e.msg)")
                    inputError(e.msg, e.code, hint: e.hint, policyCode: e.policyCode)
                    if !EmergencyStopPolicy.canContinue(after: e.code, continueOnError: coe) { return e.code }
                    worst = e.code
                }
            }
            return worst
        }
        defer { markIfMutating(top) }
        try execute(top); return 0
    } catch let e as XErr { err("error: " + e.msg); inputError(e.msg, e.code, hint: e.hint, policyCode: e.policyCode); return e.code }
    catch { err("error: \(error)"); inputError("\(error)", 1); return 1 }
}

// MARK: - 守护进程（Unix socket，只允许当前用户连接）
// 协议：客户端发一个 JSON 请求（v、proto、argv、cwd、env、delay、stdin），写完关闭写端。
// proto 2 的回复是二进制帧，图像字节不用 base64：
//   "XYZ2" | int32 退出码 | u32 长度 + 标准输出 | u32 长度 + 标准错误 | u32 长度 + 二进制（--stdout 的图像），整数都是大端。
// 版本不一致时总是回 JSON {"code":98}（旧客户端也看得懂），客户端改为自己执行。
// 启动锁：~/.xyzlcu/sock.lock 上的 fcntl 写锁，守护进程从启动到退出一直持有。客户端连不上时看一眼这把锁：
// 有人持有 = 守护进程正在启动，等它（最多 XYZLCU_CONNECT_WAIT_MS，默认 3000）；没人持有 = 没有守护进程，立刻自己执行。
func socketPath() -> String {
    if let name = namedAgentSession { return agentSessionSocketPath(name) }
    return ProcessInfo.processInfo.environment["XYZLCU_SOCKET"] ?? (NSHomeDirectory() + "/.xyzlcu/sock")
}
func makeAddr(_ path: String) -> sockaddr_un? {
    var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &a.sun_path) { buf in for (i, b) in bytes.enumerated() { buf[i] = b }; buf[bytes.count] = 0 }
    return a
}
func connectDaemon(_ path: String) -> Int32? {
    guard var a = makeAddr(path) else { return nil }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0); if fd < 0 { return nil }
    let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    if r != 0 { close(fd); return nil }
    var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
    return fd
}
/// 持有启动锁的进程 pid（没有就是 nil）
func lockHolder(_ path: String) -> pid_t? {
    let fd = open(path + ".lock", O_RDONLY); if fd < 0 { return nil }
    defer { close(fd) }
    var fl = flock(); fl.l_type = Int16(F_WRLCK); fl.l_whence = Int16(SEEK_SET)
    guard fcntl(fd, F_GETLK, &fl) == 0, fl.l_type != Int16(F_UNLCK) else { return nil }
    return fl.l_pid
}
/// 连守护进程；它正在启动时等它
func connectDaemonWaiting(_ path: String, waitMs: Int? = nil) -> Int32? {
    if let fd = connectDaemon(path) { return fd }
    guard lockHolder(path) != nil else { return nil }
    let ms = waitMs ?? Int(ProcessInfo.processInfo.environment["XYZLCU_CONNECT_WAIT_MS"] ?? "") ?? 3000
    let deadline = Date(timeIntervalSinceNow: Double(ms) / 1000)
    while Date() < deadline {
        usleep(5000)
        if let fd = connectDaemon(path) { return fd }
        if lockHolder(path) == nil { return nil }   // 启动失败退出了
    }
    return nil
}
func peerPid(_ fd: Int32) -> pid_t? {
    var pid: pid_t = 0; var len = socklen_t(MemoryLayout<pid_t>.size)
    return getsockopt(fd, 0 /* SOL_LOCAL */, 0x002 /* LOCAL_PEERPID */, &pid, &len) == 0 && pid > 0 ? pid : nil
}
func writeAll(_ fd: Int32, _ d: Data) -> Bool {
    d.withUnsafeBytes { p -> Bool in
        var off = 0
        while off < d.count { let n = write(fd, p.baseAddress! + off, d.count - off); if n <= 0 { return false }; off += n }
        return true
    }
}
func readAll(_ fd: Int32) -> Data {
    var d = Data(); var buf = [UInt8](repeating: 0, count: 1 << 18)
    while true { let n = read(fd, &buf, buf.count); if n <= 0 { break }; d.append(buf, count: n) }
    return d
}
struct RunResult { var code: Int32; var out: String; var err: String; var bin: Data? }
func encodeFrame(_ r: RunResult) -> Data {
    let o = Data(r.out.utf8), e = Data(r.err.utf8), b = r.bin ?? Data()
    var d = Data(capacity: 20 + o.count + e.count + b.count)
    d.append(contentsOf: Array("XYZ2".utf8))
    func u32(_ v: UInt32) { d.append(contentsOf: [UInt8(v >> 24), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)]) }
    u32(UInt32(bitPattern: r.code))
    u32(UInt32(o.count)); d.append(o); u32(UInt32(e.count)); d.append(e); u32(UInt32(b.count)); d.append(b)
    return d
}
func decodeFrame(_ d: Data) -> RunResult? {
    let a = [UInt8](d)
    guard a.count >= 20, a[0] == 0x58, a[1] == 0x59, a[2] == 0x5A, a[3] == 0x32 else { return nil }
    var i = 4
    func u32() -> Int? { guard i + 4 <= a.count else { return nil }; defer { i += 4 }; return Int(a[i]) << 24 | Int(a[i+1]) << 16 | Int(a[i+2]) << 8 | Int(a[i+3]) }
    func bytes() -> Data? { guard let n = u32(), i + n <= a.count else { return nil }; defer { i += n }; return Data(a[i..<(i+n)]) }
    guard let c = u32(), let o = bytes(), let e = bytes(), let b = bytes(), i == a.count else { return nil }
    return RunResult(code: Int32(bitPattern: UInt32(c)), out: String(decoding: o, as: UTF8.self), err: String(decoding: e, as: UTF8.self), bin: b.isEmpty ? nil : b)
}
/// 发一条请求给守护进程。nil = 守护进程不在或版本不一致（调用方改为自己执行）
func daemonRequest(_ argv: [String], stdin: String? = nil, wait: Bool = true) -> RunResult? {
    guard let fd = wait ? connectDaemonWaiting(socketPath()) : connectDaemon(socketPath()) else { return nil }
    defer { close(fd) }
    var req: [String: Any] = ["v": version, "proto": 2, "argv": argv, "cwd": FileManager.default.currentDirectoryPath]
    // The daemon has no batch ownership across connections. This optional
    // coordinate may only stop a subsequent step, never authorize input.
    if inMCPPointerSequence, let point = lastAgentPostedPointer {
        req["previousSharedPointer"] = [point.x, point.y]
    }
    if let d = ProcessInfo.processInfo.environment["XYZLCU_DELAY"], let n = Int(d) { req["delay"] = n }
    var env: [String: String] = [:]
    for k in forwardedEnv { if let v = ProcessInfo.processInfo.environment[k] { env[k] = v } }
    if inMCPPointerSequence, commandVerb(argv) == "move" { env["XYZLCU_MCP_MOVE_RECEIPT"] = "1" }
    req["env"] = env
    if let s = stdin { req["stdin"] = s }
    let timeout = SocketExchangeBudget.timeoutMs(ProcessInfo.processInfo.environment["XYZLCU_SOCKET_TIMEOUT_MS"])
    guard let start = SocketExchangeBudget.monotonicMilliseconds() else {
        return RunResult(code: 4, out: "", err: "error: monotonic clock unavailable; no request sent.\n", bin: nil)
    }
    req["deadlineMonotonicMs"] = start + Int64(timeout)
    let budget = SocketExchangeBudget(milliseconds: timeout)
    guard let body = try? JSONSerialization.data(withJSONObject: req), body.count <= SocketExchangeBudget.requestBytes,
          SocketExchangeBudget.nonblocking(fd) else {
        return RunResult(code: 4, out: "", err: "error: daemon request exceeds budget or socket configuration failed; no request sent.\n", bin: nil)
    }
    func uncertain() -> RunResult {
        RunResult(code: 75, out: "", err: "error: TRANSPORT_OUTCOME_UNCERTAIN; daemon may have executed the command. Inspect target before retrying; no local fallback.\n", bin: nil)
    }
    guard budget.write(fd, body), shutdown(fd, SHUT_WR) == 0,
          let resp = budget.read(fd, maximum: SocketExchangeBudget.replyBytes) else { return uncertain() }
    if let r = decodeFrame(resp) { return r }
    // JSON 回复：版本不一致（98）或者旧版本守护进程
    if let j = try? JSONSerialization.jsonObject(with: resp) as? [String: Any], let code = j["code"] as? Int {
        if code == 98 {
            // This is the only wire reply that can authorize a different
            // executor. Match the C client and reject ambiguous JSON first.
            guard resp.count <= 4096, !resp.contains(0x5c),
                  let number = j["code"] as? NSNumber, !CFNumberIsFloatType(number),
                  let old = j["version"] as? String, old != version, (1...128).contains(old.utf8.count),
                  old.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                      (97...122).contains($0) || [43, 45, 46].contains($0) }) else { return uncertain() }
            do {
                let strict = try JSONValue.parse(resp, maximumBytes: 4096, maximumDepth: 1)
                guard strict == .object(["code": .number(98), "err": .string("version mismatch"),
                                         "version": .string(old)]) else { return uncertain() }
            } catch { return uncertain() }
            daemonVersionSeen = old; return nil
        }
        guard let resultCode = Int32(exactly: code), let output = j["out"] as? String, let error = j["err"] as? String else { return uncertain() }
        return RunResult(code: resultCode, out: output, err: error,
                         bin: (j["bin"] as? String).flatMap { Data(base64Encoded: $0) })
    }
    return uncertain()
}
/// 守护进程回 98（版本不一致）时带回的它的版本
var daemonVersionSeen: String? = nil
/// 已经读掉的标准输入（转发失败改为进程内执行时用，不能再读一次）
var consumedStdin: String? = nil
func versionLess(_ a: String, _ b: String) -> Bool {
    let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
    for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p < q } }
    return false
}
/// 守护进程比自己旧（升级后没重启）：停掉它、用当前版本重新启动，再发一次。
/// 守护进程更新（旧客户端）时不动它，改为进程内执行。XYZLCU_AUTO_RESTART=0 关闭。
/// 多个客户端同时发现时用 ~/.xyzlcu/sock.restart 上的文件锁排队，拿到锁后先重试一次，已经被别人重启好了就直接用。
func requestRestartingStale(_ argv: [String], stdin: String?) -> RunResult? {
    daemonVersionSeen = nil
    if let r = daemonRequest(argv, stdin: stdin) { return r }
    // A development build and an installed release must never replace one
    // another automatically. Preserve the regular pre-dispatch mismatch path.
    guard let old = daemonVersionSeen, !version.contains("-dev."), !old.contains("-dev."),
          versionLess(old, version), ProcessInfo.processInfo.environment["XYZLCU_AUTO_RESTART"] != "0" else { return nil }
    let lfd = open(socketPath() + ".restart", O_CREAT | O_RDWR, 0o600)
    if lfd >= 0 { flock(lfd, LOCK_EX) }
    defer { if lfd >= 0 { flock(lfd, LOCK_UN); close(lfd) } }
    daemonVersionSeen = nil
    if let r = daemonRequest(argv, stdin: stdin) { return r }
    guard let again = daemonVersionSeen, !again.contains("-dev."), versionLess(again, version) else { return nil }
    // 新守护进程的权限跟着启动它的进程走：自己没有辅助功能 + 录屏权限就不重启，免得把守护进程的权限降下来
    guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess() else {
        FileHandle.standardError.write("xyzlcu: 保留旧守护进程 \(again) 的现有授权，当前命令直接在新版本中执行。\n".data(using: .utf8)!)
        return nil
    }
    FileHandle.standardError.write("xyzlcu: 守护进程是旧版本 \(again)，自动重启为 \(version)\n".data(using: .utf8)!)
    guard stopDaemon(quiet: true) == 0, serveBackground(quiet: true) == 0 else { return nil }
    return daemonRequest(argv, stdin: stdin)
}
/// 客户端：把整条命令转发给守护进程。守护进程不在或版本不一致时返回 nil（改为进程内执行）
func forward(_ top: [String]) -> Int32? {
    var stdin: String? = nil
    if top.first == "batch", let bo = try? batchOptions(Array(top.dropFirst()), allowInline: true), bo.rest.isEmpty, bo.inline.isEmpty {
        // 先确认守护进程在，再读标准输入（不在的话标准输入要留给进程内执行）
        guard let fd = connectDaemonWaiting(socketPath()) else { return nil }
        close(fd)
        stdin = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
        consumedStdin = stdin
    }
    let isolated = commandVerb(top).map(ReadIsolationPolicy.commands.contains) == true && ProcessInfo.processInfo.environment["XYZLCU_READ_ISOLATION_MS"] != nil
    let required = ProcessInfo.processInfo.environment["XYZLCU_DAEMON"] == "1"
    if required { daemonVersionSeen = nil }
    let response = isolated || required ? daemonRequest(top, stdin: stdin) : requestRestartingStale(top, stdin: stdin)
    if required, !isolated, response == nil, daemonVersionSeen != nil {
        errOut("error: DAEMON_VERSION_MISMATCH. A matching daemon is required. No local fallback.")
        return 5
    }
    guard let r = response else { return nil }
    if !r.out.isEmpty { FileHandle.standardOutput.write(Data(r.out.utf8)) }
    if let b = r.bin { FileHandle.standardOutput.write(b) }
    if !r.err.isEmpty { FileHandle.standardError.write(Data(r.err.utf8)) }
    return r.code
}
/// 在本进程里执行并收集输出（守护进程处理请求、MCP 自己执行时用）
func runCaptured(_ argv: [String], stdin: String = "", previousSharedPointer: CGPoint? = nil) -> RunResult {
    let savedOut = outBuf
    outBuf = ""; var errText = ""; binOut = nil; binMeta = nil
    let code = runMain(argv, stdinText: { stdin }, err: { errText += $0 + "\n" },
                       previousSharedPointer: previousSharedPointer)
    if code != 0, let before = inputFrontmostBefore {
        errText += jsonText(contentionEvidence(["frontmostBefore": before])) + "\n"
    }
    if let m = binMeta { errText = m + "\n" + errText }
    let r = RunResult(code: code, out: outBuf ?? "", err: errText, bin: binOut)
    outBuf = savedOut; binOut = nil; binMeta = nil
    return r
}
func handle(_ data: Data) -> (Data, Bool) {
    reapIsolatedReadWorker()
    func json(_ o: [String: Any]) -> Data { (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{\"code\":1}".utf8) }
    guard let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let argv = req["argv"] as? [String] else {
        return (json(["code": 1, "out": "", "err": "bad request"]), false)
    }
    let proto = req["proto"] as? Int ?? 1
    // __stop remains version-independent, but must not execute after expiry.
    if argv.first != "__stop", req["v"] as? String != version {
        return (json(["code": 98, "err": "version mismatch", "version": version]), false)
    }
    var wireDeadline: Int64?
    if let raw = req["deadlineMonotonicMs"] {
        let now = SocketExchangeBudget.monotonicMilliseconds()
        let deadline = (raw as? NSNumber).flatMap { number -> Int64? in
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            return Int64(number.stringValue)
        }
        guard let now, let deadline, deadline > now, deadline - now <= 120_000 else {
            let r = RunResult(code: 75, out: "", err: "error: REQUEST_DEADLINE_EXPIRED; daemon refused before execution.\n", bin: nil)
            return (proto >= 2 ? encodeFrame(r) : json(["code": Int(r.code), "out": r.out, "err": r.err]), false)
        }
        wireDeadline = deadline
    }
    if argv.first == "__stop" {
        let r = RunResult(code: 0, out: "ok\n", err: "", bin: nil)
        return (proto >= 2 ? encodeFrame(r) : json(["code": 0, "out": "ok\n", "err": ""]), true)
    }
    var previousSharedPointer: CGPoint?
    if let raw = req["previousSharedPointer"] {
        guard proto == 2, wireDeadline != nil, let pair = raw as? [NSNumber], pair.count == 2,
              pair.allSatisfy({ CFGetTypeID($0) != CFBooleanGetTypeID() && $0.doubleValue.isFinite &&
                               abs($0.doubleValue) <= Double(Int32.max) }) else {
            let r = RunResult(code: 6, out: "", err: "INVALID_POINTER_CHECKPOINT; request refused.\n", bin: nil)
            return (proto >= 2 ? encodeFrame(r) : json(["code": 6, "out": "", "err": r.err]), false)
        }
        previousSharedPointer = CGPoint(x: pair[0].doubleValue, y: pair[1].doubleValue)
    }
    let previousDeadline = inheritedCommandDeadlineMs
    let previousEnvironment = envOverlay
    let previousDirectory = FileManager.default.currentDirectoryPath
    inheritedCommandDeadlineMs = wireDeadline
    defer {
        inheritedCommandDeadlineMs = previousDeadline
        envOverlay = previousEnvironment
        _ = FileManager.default.changeCurrentDirectoryPath(previousDirectory)
    }
    if let cwd = req["cwd"] as? String { FileManager.default.changeCurrentDirectoryPath(cwd) }
    let savedInheritedDelay = inheritedStepDelay
    inheritedStepDelay = req["delay"] as? Int
    defer { inheritedStepDelay = savedInheritedDelay; batchStepDelay = nil; batchSpeedProfile = nil }
    envOverlay = req["env"] as? [String: String] ?? [:]
    let r: RunResult
    if commandVerb(argv).map(ReadIsolationPolicy.commands.contains) == true, let raw = envOverlay["XYZLCU_READ_ISOLATION_MS"] {
        r = isolatedWaitText(argv, timeoutRaw: raw)
    } else {
        r = runCaptured(argv, stdin: req["stdin"] as? String ?? "", previousSharedPointer: previousSharedPointer)
    }
    inheritedStepDelay = savedInheritedDelay
    if proto >= 2 { return (encodeFrame(r), false) }
    var resp: [String: Any] = ["code": Int(r.code), "out": r.out, "err": r.err]
    if let b = r.bin { resp["bin"] = b.base64EncodedString() }
    return (json(resp), false)
}
var lockFd: Int32 = -1
func serve() throws -> Never {
    let path = socketPath()
    let dir = (path as NSString).deletingLastPathComponent
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    chmod(dir, 0o700)
    // 启动锁：同一时间只有一个守护进程；拿不到锁说明已经有一个在运行或正在启动，等它好了直接返回（幂等）
    lockFd = open(path + ".lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    guard lockFd >= 0 else { try fail("打不开锁文件: \(path).lock") }
    var fl = flock(); fl.l_type = Int16(F_WRLCK); fl.l_whence = Int16(SEEK_SET)
    if fcntl(lockFd, F_SETLK, &fl) != 0 {
        let holder = lockHolder(path)
        let up = connectDaemonWaiting(path, waitMs: 5000).map { close($0); return true } ?? false
        FileHandle.standardError.write("守护进程已经在运行\(holder.map { "（pid \($0)）" } ?? "")\(up ? "" : "，但还没有开始接受连接")：\(path)\n".data(using: .utf8)!)
        exit(up ? 0 : 1)
    }
    // 拿到锁了。socket 还能连上，说明是不用锁文件的旧版本守护进程
    if let fd = connectDaemon(path) {
        close(fd); try fail("有一个旧版本的守护进程在运行（\(path)），先执行 xyzlcu serve --stop")
    }
    unlink(path)   // 没有活着的守护进程，留下的 socket 文件是旧的
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0, var a = makeAddr(path) else {
        if fd >= 0 { close(fd) }
        try fail("无法创建 socket: \(path)")
    }
    let old = umask(0o077)
    let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    umask(old)
    guard r == 0 else { try fail("bind 失败: \(String(cString: strerror(errno)))") }
    chmod(path, 0o600)
    guard listen(fd, 64) == 0 else { try fail("listen 失败") }
    ftruncate(lockFd, 0); let pidLine = "\(getpid())\n"; _ = pidLine.withCString { write(lockFd, $0, strlen($0)) }
    daemonMode = true
    watchApps()
    startDaemonSafetyMonitors()
    // 客户端提前断开（比如只是探测守护进程在不在）时，写回复会触发 SIGPIPE，不忽略的话守护进程会直接退出
    signal(SIGPIPE, SIG_IGN)
    for sig in [SIGINT, SIGTERM, SIGHUP] {
        signal(sig, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        src.setEventHandler { unlink(path); exit(0) }
        src.resume(); signalSources.append(src)
    }
    let me = getuid()
    FileHandle.standardError.write("xyzlcu \(version) 守护进程已启动 pid=\(getpid()) socket=\(path)\n".data(using: .utf8)!)
    Thread {
        DaemonSocketServer().run(listener: fd, path: path, owner: me)
    }.start()
    // Prewarming is opt-in; ordinary daemon startup does not acquire screen content.
    DispatchQueue.main.async {
        guard ProcessInfo.processInfo.environment["XYZLCU_PREWARM"] == "1" else { return }
        let request = SCKCaptureRequest()
        if #available(macOS 14.0, *), screenTrusted() { _ = shareableContent(maxAge: 0, request: request) }
        prewarmMainDisplay(request)
    }
    RunLoop.main.run()
    exit(0)
}
var signalSources: [DispatchSourceSignal] = []
/// serve --background：在新会话里启动守护进程（不随终端 / 工具调用结束而退出），等它能接受连接再返回
func serveBackground(quiet: Bool = false) -> Int32 {
    let path = socketPath()
    if let fd = connectDaemonWaiting(path) { close(fd); if !quiet { FileHandle.standardError.write("守护进程已经在运行：\(path)\n".data(using: .utf8)!) }; return 0 }
    let exe = Bundle.main.executablePath ?? CommandLine.arguments[0]
    let dir = (path as NSString).deletingLastPathComponent
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let log = dir + "/serve.log"
    var attr: posix_spawnattr_t? = nil; posix_spawnattr_init(&attr); defer { posix_spawnattr_destroy(&attr) }
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
    var fa: posix_spawn_file_actions_t? = nil; posix_spawn_file_actions_init(&fa); defer { posix_spawn_file_actions_destroy(&fa) }
    posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0)
    posix_spawn_file_actions_addopen(&fa, 1, log, O_WRONLY | O_CREAT | O_APPEND, 0o600)
    posix_spawn_file_actions_adddup2(&fa, 1, 2)
    var env = ProcessInfo.processInfo.environment; env["XYZLCU_DAEMON"] = "0"
    let envp = env.map { strdup("\($0.key)=\($0.value)") } + [nil]
    let argv = [strdup(exe), strdup("serve"), nil]
    defer { for p in envp { free(p) }; for p in argv { free(p) } }
    var pid: pid_t = 0
    let rc = posix_spawn(&pid, exe, &fa, &attr, argv, envp)
    guard rc == 0 else { FileHandle.standardError.write("启动失败: \(String(cString: strerror(rc)))\n".data(using: .utf8)!); return 1 }
    let deadline = Date(timeIntervalSinceNow: 8)
    while Date() < deadline {
        if let fd = connectDaemon(path) { close(fd); if !quiet { out(["running": true, "pid": Int(lockHolder(path) ?? pid), "socket": path, "log": log]) }; return 0 }
        var st: Int32 = 0
        if waitpid(pid, &st, WNOHANG) == pid { break }   // 退出了（比如已经有一个在运行）
        usleep(10000)
    }
    if let fd = connectDaemon(path) { close(fd); if !quiet { out(["running": true, "socket": path, "log": log]) }; return 0 }
    FileHandle.standardError.write("守护进程没有启动起来，见 \(log)\n".data(using: .utf8)!)
    return 1
}
/// 等守护进程真正退出（锁释放），免得马上启动的新守护进程拿不到锁
func waitSocketGone(_ path: String) { for _ in 0..<150 where lockHolder(path) != nil { usleep(10000) } }
/// serve --stop：新版本直接停；版本不一致的旧守护进程（不认 __stop）按 socket 对端 pid 发 SIGTERM
func stopDaemon(quiet: Bool = false) -> Int32 {
    let path = socketPath()
    guard let fd = connectDaemonWaiting(path) else { FileHandle.standardError.write("守护进程没有运行\n".data(using: .utf8)!); return 1 }
    let pid = peerPid(fd)
    guard let now = SocketExchangeBudget.monotonicMilliseconds() else { close(fd); return 75 }
    let req: [String: Any] = ["v": version, "proto": 2, "argv": ["__stop"], "deadlineMonotonicMs": now + 5_000]
    let budget = SocketExchangeBudget(milliseconds: 5_000)
    guard SocketExchangeBudget.nonblocking(fd), let body = try? JSONSerialization.data(withJSONObject: req),
          budget.write(fd, body), shutdown(fd, SHUT_WR) == 0,
          let resp = budget.read(fd, maximum: SocketExchangeBudget.replyBytes) else {
        close(fd)
        FileHandle.standardError.write(Data("error: stop request outcome uncertain; inspect daemon status.\n".utf8))
        return 75
    }
    close(fd)
    if let r = decodeFrame(resp) {
        if r.code == 0 { if !quiet { print("ok") }; waitSocketGone(path); return 0 }
        FileHandle.standardError.write(Data(r.err.utf8))
        return r.code
    }
    if let p = pid, (pathOf(p) as NSString).lastPathComponent.hasPrefix("xyzlcu") {
        kill(p, SIGTERM)
        for _ in 0..<100 { if kill(p, 0) != 0 { break }; usleep(20000) }
        if !quiet { print("ok（停掉了旧版本的守护进程 pid \(p)）") }; return 0
    }
    FileHandle.standardError.write("停不掉：守护进程没有正常回复\n".data(using: .utf8)!)
    return 1
}

// MARK: - MCP 服务器（stdio，给只支持 MCP 的客户端用；工具调用直接发给守护进程，没有守护进程就在本进程里执行，不起子进程）
/// 默认可在本进程中执行。明确要求共享守护进程时，工具调用不能切换执行者。
var mcpUseDaemon = true
func mcpRunSelf(_ argv: [String]) -> RunResult {
    let environment = ProcessInfo.processInfo.environment
    let setting = environment["XYZLCU_DAEMON"]
    let canShare = namedAgentSession == nil && mcpUseDaemon && setting != "0"
    let identityOptions: Set<String> = ["--assurance", "--consumer", "--request-fd", "--proof-protocol", "--hmac-key-fd", "--thumbnails", "--show-all"]
    let identityCommands: Set<String> = ["capabilities", "identity-observe", "identity-check", "open-app", "bind-window", "mcp-config"]
    let localOnly = argv.contains(where: identityOptions.contains) || commandVerb(argv).map(identityCommands.contains) == true
    if setting == "1" && (!canShare || localOnly) {
        return readIsolationError("MCP_DAEMON_ROUTE_CONFLICT", "This tool or named session requires local execution. No command sent.", code: 5)
    }
    if commandVerb(argv).map(ReadIsolationPolicy.commands.contains) == true, environment["XYZLCU_READ_ISOLATION_MS"] != nil {
        if canShare,
           let result = daemonRequest(argv) { return result }
        return readIsolationError("READ_ISOLATION_UNAVAILABLE", "Explicit isolation requires a current daemon; no local fallback.", code: 6)
    }
    func checkedDaemonResult(_ result: RunResult) -> RunResult {
        var r = result
        if inMCPPointerSequence, r.code == 0, let verb = commandVerb(argv) {
            // A daemon runs individual MCP steps in distinct requests.
            // Keep the anchor only in this MCP client and only until this
            // batch returns. Never derive it from an arbitrary field value.
            if let receipt = UserTakeoverPolicy.pointerReceipt(verb: verb, reply: r.out) {
                lastAgentPostedPointer = CGPoint(x: receipt.position.x, y: receipt.position.y)
                if receipt.plainMove { r.out = "ok\n" }
            } else if verb == "move" {
                return RunResult(code: 75, out: "", err: "POINTER_RECEIPT_UNCERTAIN; move may have executed. Inspect before continuing.\n", bin: nil)
            }
        }
        return r
    }
    if setting == "1" {
        // A successful connection followed by a broken reply returns 75
        // unchanged. Only an unavailable connection or explicit mismatch is nil.
        guard let result = daemonRequest(argv) else {
            return readIsolationError("MCP_DAEMON_REQUIRED", "A running daemon with the same version is required. No local fallback.", code: 5)
        }
        return checkedDaemonResult(result)
    }
    if canShare, !localOnly, let r = requestRestartingStale(argv, stdin: nil) { return checkedDaemonResult(r) }
    return runCaptured(argv)
}

func mcpTools() -> [[String: Any]] {
    let s: [String: Any] = ["type": "string"], n: [String: Any] = ["type": "number"], b: [String: Any] = ["type": "boolean"]
    let integer: [String: Any] = ["type": "integer", "minimum": 1]
    func t(_ name: String, _ desc: String, _ props: [String: Any] = [:], _ req: [String] = [], readOnly: Bool = false) -> [String: Any] {
        var p = props
        if !["check", "apps", "windows", "cursor", "batch", "xyzlcu", "activate"].contains(name) {
            p["pid"] = integer; p["app"] = s; p["background"] = b
        }
        p["assert_no_contention"] = b
        p["allow_foreground"] = b; p["allow_global"] = b
        p["lane"] = s
        if !readOnly { p["allowGlobal"] = ["type": "boolean", "default": false] }
        if !readOnly { p["expect_front"] = s }
        var schema: [String: Any] = ["type": "object", "properties": p]
        if ["locate", "locate_click", "checked_click"].contains(name) {
            p["speed"] = s
            schema["additionalProperties"] = false
            schema["properties"] = p
        }
        if name == "observe" || name == "ocr" {
            p["pid"] = ["type": "integer", "minimum": 1, "maximum": Int32.max]
            p["app"] = ["type": "string", "minLength": 1, "description": "App name or bundle ID. Omit pid."]
            schema["properties"] = p
        }
        if ["windows", "ocr", "observe"].contains(name) { schema["additionalProperties"] = false }
        if !req.isEmpty { schema["required"] = req }
        return ["name": name, "description": desc, "inputSchema": schema,
                "annotations": ["readOnlyHint": readOnly, "destructiveHint": !readOnly]]
    }
    let selectors: [String: Any] = ["role": s, "title": s, "contains": b, "index": integer, "window": s, "ref": ["oneOf": [integer, s]]]
    return [
        ["name": "focus_status", "description": "Read the selected window and border status.",
         "inputSchema": ["type": "object", "properties": [:] as [String: Any], "additionalProperties": false],
         "annotations": ["readOnlyHint": true, "destructiveHint": false]],
        ["name": "focus", "description": "Start, switch, inspect, or stop control of one window. Start defaults to the frontmost app and accepts no_border. Switch requires window_id and keeps the current selection if the new window is unavailable.",
         "inputSchema": ["type": "object", "additionalProperties": false, "properties": [
            "action": ["type": "string", "enum": ["start", "switch", "status", "stop"], "default": "status"],
            "app": s, "pid": integer, "window_id": integer, "no_border": b, "lane": s
         ]], "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        t("lock", "Lock one window for background AX actions. unlock releases; status inspects.", ["window_title": s, "window_id": integer, "unsafe": b, "unlock": b, "status": b]),
        t("check", "Read permissions and host. Screen preflight alone does not verify capture. With screen-recording, probe_window explicitly tests the focused window in memory and returns no image.",
          ["permission": ["type": "string", "enum": MacPermission.allCases.map(\.rawValue)], "probe_window": b], readOnly: true),
        t("screenshot", "Capture JPEG at half scale by default. max_side caps pixels. Metadata maps pixels to points. Prefer the AX text tree (ax with compact, observe) first; take a screenshot only when pixels are needed, and use max_side=1280 for a compact image.",
          ["window": s, "title": s, "window_id": integer, "region": s, "display": integer, "scale": n, "quality": n, "max_side": integer, "diff": b], readOnly: true),
        t("observe", "On a focused web page wait_for returns web.texts after stable samples. Read AX text and numbered elements. In focus, guard_refs=true returns #N@UUID for one attempted write in this process. Copy the entire ref. Renumbering invalidates it. No guarded refs on incomplete output. For focused deltas, start with delta=true, then pass delta=true and since=<snapshot>. Apply patches in reverse and refresh refs. With delta and the latest matching since, wait_change_ms polls once per 80 ms for up to 2000 ms. Inspect wait.status. Elapsed does not prove continuous stability. In focus, controls_only skips AXValue and static text. Labels may still disclose content. Hints flag duplicated or empty titles within the projection.", MCPInputContract.observationFields.merging(["wait_for": s, "stable_ms": integer, "timeout_ms": integer, "min_texts": integer]) { _, value in value }, readOnly: true),
        ["name": "act",
         "description": "For a focused press use expected_title and wait_for for a new stable web marker. Re-check the compact ref, perform one scoped action and read back the target. verified concerns that target only. Optional observe=true requires a fresh ref from observe with guard_refs and delta. It returns postObservation with the same output settings. Check the actual effect independently. Never replay uncertain work.",
         "inputSchema": ["type": "object", "additionalProperties": false, "required": ["ref"],
            "properties": ["ref": s, "action": ["type": "string", "enum": ["press", "set_text"]], "text": s, "observe": b, "expected_title": s, "wait_for": s, "stable_ms": integer, "timeout_ms": integer, "min_texts": integer]],
         "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        ["name": "verify_text",
         "description": "Read-only comparison of an ordinary text field. Use a fresh ref from focused observe with guard_refs=true and the complete expected string (empty allowed, up to 65536 UTF-16 units). Reports matched, different or unstable across three samples. Does not return either value. Never use for credentials or as permission to replay.",
         "inputSchema": MCPInputContract.verifyText,
         "annotations": ["readOnlyHint": true, "destructiveHint": false]],
        ["name": "dry_run",
         "description": "Resolve compact #N, re-check identity, highlight the target, and return the planned action without mutating the app.",
         "inputSchema": ["type": "object", "additionalProperties": false, "required": ["ref"],
            "properties": ["ref": s, "action": ["type": "string", "enum": ["press", "set_text", "point", "circle"]], "label": s]],
         "annotations": ["readOnlyHint": true, "destructiveHint": false]],
        ["name": "guide",
         "description": "Point at or circle compact #N with an optional label. Never clicks, types, or otherwise acts.",
         "inputSchema": ["type": "object", "additionalProperties": false, "required": ["ref"],
            "properties": ["ref": s, "label": s, "circle": b]],
         "annotations": ["readOnlyHint": true, "destructiveHint": false]],
        t("apps", "List GUI apps and the frontmost pid.", readOnly: true),
        t("windows", "List on-screen windows. Filter by pid or exact app name or bundle ID. Set all to include other window layers.", ["app": s, "pid": integer, "all": b], readOnly: true),
        t("cursor", "Read pointer position in global points.", readOnly: true),
        t("ax", "Read AX tree. focus=web limits full and compact trees to web areas. text or max implies compact. text includes visible static text.",
          ["depth": integer, "compact": b, "menu": b, "text": b, "max": integer, "focus": ["type": "string", "enum": ["content", "window", "web"]]], readOnly: true),
        t("find", "Find by role/title. Returns frame, enabled and focused.", selectors.filter { $0.key != "ref" }, readOnly: true),
        t("click_element", "AXPress a control by ref or selector; fallback click stays in target process when locked.", selectors),
        t("set_text", "Replace a text field via AX and verify readback. Named background sessions may explicitly select the AX selection replacement route. No activation.", selectors.merging(["text": s, "via": ["type": "string", "enum": ["auto", "ax", "ax-selection"]]]) { _, b in b }, ["text"]),
        ["name": "worker_status",
         "description": "Read the latest retained scoped AX worker receipt in this namespace. AX success is not business verification. No target action.",
         "inputSchema": ["type": "object", "additionalProperties": false, "properties": ["task_id": s]],
         "annotations": ["readOnlyHint": true, "destructiveHint": false]],
        t("press", "Deep AXPress by role and text substring, including child labels. nth is 1-based; list inspects; popups auto-async.",
          ["role": s, "title": s, "nth": integer, "list": b, "async": b, "window": s, "ax_timeout_ms": integer]),
        t("select_popup_item", "Open a native popup asynchronously, then AXPress its menu item.", ["popup": s, "item": s, "timeout": n, "nth": integer], ["popup", "item"]),
        ["name": "file_panel",
         "description": "Inspect or operate the exact attached open-file panel in the active focus session. At most one action. Confirmation requires an enabled confirmation control and explicit provider file-path evidence. Explicit open_path uses the owned native ColumnView file item action; receiving-app acceptance requires independent verification.",
         "inputSchema": ["type": "object", "additionalProperties": false, "properties": [
            "location": s, "filename": s, "select_path": s, "row_select_path": s, "open_path": s, "expand_path": s, "confirm_path": s,
            "cancel": b, "assert_no_contention": b
         ]], "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        ["name": "range_control",
         "description": "Inspect or set an exact native slider by AXIdentifier and expected old value. No drag or global input.",
         "inputSchema": ["type": "object", "additionalProperties": false, "required": ["range_id"],
            "properties": ["range_id": s, "expected_value": ["type": "number"], "set_value": ["type": "number"]]],
         "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        ["name": "web_choice",
         "description": "Choose an exact enabled button in an already-open labelled group of a single webpage. Require unique separate state button title change and group closure. No global input.",
         "inputSchema": ["type": "object", "additionalProperties": false, "required": ["group", "item", "before_title", "after_title"],
            "properties": ["group": s, "item": s, "before_title": s, "after_title": s]],
         "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        ["name": "table_rows",
         "description": "Inspect a bounded native AXTable row page by exact AXIdentifier; or select one visible row by zero-based index and exact first-cell text; or set that table's vertical scroll fraction. Actions are mutually exclusive.",
         "inputSchema": MCPInputContract.tableRows,
         "annotations": ["readOnlyHint": false, "destructiveHint": true]],
        t("scroll_to", "Reveal a matching control using AX scrolling and bounded traversal.", ["role": s, "title": s, "contains": b, "window": s, "index": integer]),
        t("wait_text", "Poll AX text/value until substring appears, or disappears with gone.", ["text": s, "timeout": n, "gone": b], ["text"], readOnly: true),
        t("click", "Click x,y or a background selector (--role/--title/--id/--ref). Locked coordinates are window-relative; AX/pid routes preserve pointer.", ["x": n, "y": n, "right": b, "double": b, "hold": n, "via": s, "speed": s, "role": s, "title": s, "id": s, "ref": s, "contains": b]),
        t("type_text", "Insert Unicode text. Background text fields prefer focused AX writes with readback.", ["text": s, "window": s, "via": s], ["text"]),
        t("key", "Press combos, e.g. cmd+s. Background prefers AX menus then pid events.", ["keys": ["type": "array", "items": s], "via": s, "hold": n, "speed": s], ["keys"]),
        t("activate", "Bring an app to the front.", ["app": s], ["app"]),
        t("batch", "Run command strings in sequence; returns each result. Stops on error by default. Pack sequential actions (open, move, click, type, key, scroll, wait, ax, observe, screenshot, cursor, windows) into one batch call instead of one round trip per step. Each step honours --speed normal|fast|turbo|instant|hyper / XYZLCU_SPEED / the menu-bar speed. Read the AX text tree (ax compact / observe) before taking screenshots.", ["steps": ["type": "array", "items": s], "continue_on_error": b], ["steps"]),
        t("run_plan", "Execute a local multi-step plan with wait_for_text / wait_for_element / wait_for_window / assert_text / assert_element and existing action steps. Waits poll on the Mac; no extra LLM round-trip.",
          ["steps": ["type": "array"], "plan": s, "continue_on_error": b, "stop_on_error": b]),
        t("locate", "Pin window_id. Use buttons=true alone to suggest up to eight distinct AX buttons without a screenshot. Or find a control with point=true to highlight it, exact=true for an exact label or ax_only=true to avoid screenshots. Pressable AX results include match for reviewed locate_click.",
          ["text": s, "query": s, "role": s, "title": s, "id": s, "contains": b, "window_title": s, "window_id": integer, "exact": b, "ax_only": b, "point": b, "buttons": b], readOnly: true),
        t("locate_click", "Locate and click once. Exact label by default. Use expect_match from locate for a reviewed AXPress on the same window. A dispatch is not proof of the business result.",
          ["text": s, "query": s, "role": s, "title": s, "id": s, "contains": b, "window_title": s, "window_id": integer, "exact": b, "ax_only": b, "expect_match": s]),
        t("drag", "Drag from x1,y1 to x2,y2, or follow --points. Background posts PID events without moving the shared pointer.",
          ["x": n, "y": n, "x2": n, "y2": n, "points": s, "steps": integer, "duration_ms": integer]),
        t("stroke", "Multi-point background or foreground stroke. --points accepts x,y;x,y or JSON waypoints.",
          ["points": s, "steps": integer, "duration_ms": integer], ["points"]),
        t("ocr", "On-device Apple Vision OCR for a target window. Returns text blocks with confidence and window/global boxes. Optional fast requires explicit supported lang tags. Set join_lines to look up a phrase across nearby blocks on one row. Inferred lines are read-only, never click targets. Returned text can contain sensitive data.",
          ["window_id": ["type": "integer", "minimum": 1, "maximum": UInt32.max],
           "region": s, "lang": s, "query": s, "contains": b, "private": b,
           "join_lines": b, "fast": b, "min_confidence": ["type": "number", "minimum": 0, "maximum": 1],
           "one_shot": ["type": "boolean", "description": "Optional fresh capture process. Requires XYZLCU_DAEMON=0, no binding, exact pid and window_id, private=true and join_lines=true. No fallback."]], readOnly: true),
        t("dom", "Optional loopback Chrome/Electron CDP or explicit Safari JavaScript bridge. Guide mode allows status/query/text only.",
          ["subcommand": s, "selector": s, "text": s, "cdp_port": integer, "safari": b, "allow_eval": b, "eval_js": s]),
        t("mobile", "Unified iOS Simulator (simctl) and Android (adb) control. devices/screenshot are read-only.",
          ["subcommand": s, "platform": s, "device": s, "x": n, "y": n, "x2": n, "y2": n, "text": s, "url": s, "app": s]),
        t("live_stream_start", "Start the resident in-memory ScreenCaptureKit frame stream. FPS is 2...10. Identical frames are skipped. No disk writes.",
          ["fps": n, "quality": n, "window_id": integer, "display": integer], readOnly: false),
        t("live_stream_stop", "Stop the resident live frame stream and clear the in-memory ring buffer.", readOnly: false),
        t("live_stream_status", "Read live stream state, latest sequence, and skip counts.", readOnly: true),
        t("live_latest_frame", "Return the latest in-memory JPEG from the live stream without a fresh screenshot round-trip.",
          readOnly: true),
        t("checked_click", "Compare the exact target label at x,y, or snap within max_drift_pt. Input is window-local in background or lock mode, global otherwise. Returned points are global. A dispatch does not verify the effect.",
          ["x": n, "y": n, "target": s, "role": s, "window_id": integer, "window_title": s, "max_drift_pt": n, "right": b, "double": b], ["x", "y", "target"]),
        t("xyzlcu", "Run CLI arguments. Use screenshot for images; serve/record/replay are unavailable.", ["args": ["type": "array", "items": s]], ["args"]),
    ]
}

/// --stdout 截图的结果变成 MCP 内容：图像（只在这里 base64 一次）+ 元数据文本（标准错误第一行）
func mcpImageContent(_ r: RunResult) -> [[String: Any]] {
    var content: [[String: Any]] = []
    let lines = r.err.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
    let meta = lines.first.map(String.init) ?? ""
    let mime = meta.contains("\"format\":\"png\"") ? "image/png" : meta.contains("\"format\":\"heic\"") ? "image/heic" : "image/jpeg"
    if let b = r.bin { content.append(["type": "image", "data": b.base64EncodedString(), "mimeType": mime]) }
    var t = meta
    if lines.count > 1, !lines[1].isEmpty { t += "\n" + lines[1] }
    if r.bin == nil, meta.contains("\"changed\":false") { t = "unchanged\n" + t }
    content.append(["type": "text", "text": t.isEmpty ? "ok" : t])
    return content
}
/// MCP batch：一次调用执行多条命令（比如 截图 + 点击 + 验证），省掉每一步一个来回
func mcpBatch(_ steps: [String], continueOnError: Bool, allowGlobal: Bool = false) -> [String: Any] {
    inMCPPointerSequence = true
    lastAgentPostedPointer = nil
    defer { inMCPPointerSequence = false; lastAgentPostedPointer = nil }
    let t0 = Date()
    let batchStart = ProcessInfo.processInfo.systemUptime
    let budgetSeconds = Double(SocketExchangeBudget.timeoutMs(ProcessInfo.processInfo.environment["XYZLCU_BATCH_TIMEOUT_MS"])) / 1_000
    var content: [[String: Any]] = []
    var failed = false, n = 0
    outer: for step in steps {
        let parsed = parseScript(step)
        for var argv in parsed {
            guard let f = argv.first else { continue }
            if ProcessInfo.processInfo.systemUptime - batchStart >= budgetSeconds {
                content.append(["type": "text", "text": "BATCH_DEADLINE_EXPIRED; no next step sent. Earlier steps may have executed."])
                failed = true; break outer
            }
            do {
                try guardTaskControl(checkPointer: false)
            } catch {
                let refusal = error as? XErr
                let reason = refusal?.policyCode ?? "TASK_CONTROL_UNAVAILABLE"
                content.append(["type": "text", "text": "\(reason); no next step sent."])
                failed = true
                break outer
            }
            n += 1
            if f.hasPrefix("__") || ["mcp", "serve", "record", "replay", "batch", "run"].contains(f) {
                content.append(["type": "text", "text": "[\(n)] 不能放进 batch / not allowed in batch"]); failed = true
                if continueOnError { continue } else { break outer }
            }
            let isShot = f == "screenshot" && !argv.contains("--base64") && !argv.contains("--out")
                && !(argv.count > 1 && !argv[1].hasPrefix("--"))
            if isShot {
                argv.append("--stdout")
                if !argv.contains("--format") && !argv.contains("--fast") { argv += ["--format", "jpg"] }
                if !argv.contains("--scale") && !argv.contains("--fast") { argv.append("--fast") }
            }
            if allowGlobal { argv.insert("--allow-global", at: argv.firstIndex(of: "--") ?? argv.endIndex) }
            let ts = Date()
            let r = mcpRunSelf(argv)
            let ms = Int(Date().timeIntervalSince(ts) * 1000)
            if isShot && r.code == 0 {
                var c = mcpImageContent(r)
                if var last = c.popLast() { last["text"] = "[\(n)] \(batchStepName(argv)) (\(ms) ms)\n" + (last["text"] as? String ?? ""); c.append(last) }
                content += c
            } else {
                var s = r.out
                if !r.err.isEmpty { s += (s.isEmpty ? "" : "\n") + r.err }
                if r.code != 0 { s += "\nexit code \(r.code)" }
                content.append(["type": "text", "text": "[\(n)] \(batchStepName(argv)) (\(ms) ms)\n" + (s.isEmpty ? "ok" : s)])
            }
            if r.code != 0 {
                failed = true
                if !EmergencyStopPolicy.canContinue(after: r.code, continueOnError: continueOnError) { break outer }
            }
        }
    }
    content.append(["type": "text", "text": "batch: \(n) steps, \(failed ? "failed" : "ok"), \(Int(Date().timeIntervalSince(t0) * 1000)) ms"])
    return ["content": content, "isError": failed]
}
func mcpCall(_ name: String, _ a: [String: Any]) -> [String: Any] {
    func str(_ k: String) -> String? { if let v = a[k] as? String { return v }; if let v = a[k] as? NSNumber { return v.stringValue }; return nil }
    func on(_ k: String) -> Bool { (a[k] as? Bool) ?? false }
    func text(_ s: String, _ isErr: Bool = false) -> [String: Any] { ["content": [["type": "text", "text": s]], "isError": isErr] }
    func target(positional: Bool = true) -> [String] {
        if let p = str("pid") { return ["--pid", p] }
        return str("app").map { positional ? [$0] : ["--app", $0] } ?? []
    }
    if ["locate", "locate_click", "checked_click"].contains(name) {
        let kind = name == "checked_click" ? name : "locate"
        let shared: Set<String> = ["app", "pid", "window_id", "window_title", "role", "lane", "speed",
                                   "background", "assert_no_contention", "allow_foreground", "allow_global"]
        var allowed = shared
        if name != "locate" { allowed.formUnion(["allowGlobal", "expect_front"]) }
        if name == "checked_click" {
            allowed.formUnion(["x", "y", "target", "right", "double", "max_drift_pt"])
        } else {
            allowed.formUnion(["text", "query", "title", "id", "exact", "contains", "ax_only"])
            allowed.formUnion(name == "locate" ? ["point", "buttons"] : ["expect_match"])
        }
        guard Set(a.keys).isSubset(of: allowed) else { return text("Unknown \(kind) argument.", true) }
        for key in ["app", "window_title", "text", "query", "role", "title", "id", "target", "expect_match",
                    "lane", "speed", "expect_front"] where a[key] != nil {
            guard let value = a[key] as? String, !value.utf8.contains(0), value.utf8.count <= 4096,
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !value.hasPrefix("-") else { return text("Invalid \(kind) string: \(key).", true) }
        }
        for key in ["point", "buttons", "ax_only", "contains", "exact", "right", "double", "background",
                    "assert_no_contention", "allow_foreground", "allow_global", "allowGlobal"] where a[key] != nil {
            guard let value = a[key] as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else {
                return text("Invalid \(kind) boolean: \(key).", true)
            }
        }
        for key in ["window_id", "pid"] where a[key] != nil {
            guard let value = a[key] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
                  let number = UInt32(value.stringValue), number > 0,
                  key != "pid" || Int32(exactly: number) != nil else { return text("Invalid \(kind) ID.", true) }
        }
        if a["allow_global"] != nil, a["allowGlobal"] != nil, on("allow_global") != on("allowGlobal") {
            return text("Invalid \(kind) global flags.", true)
        }
        if name == "checked_click" {
            guard a["target"] != nil, !(on("right") && on("double")) else { return text("Invalid checked_click target or gesture.", true) }
            for key in ["x", "y", "max_drift_pt"] where key != "max_drift_pt" || a[key] != nil {
                guard let value = a[key] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
                      value.doubleValue.isFinite, abs(value.doubleValue) <= Double(Int32.max) else {
                    return text("Invalid checked_click number: \(key).", true)
                }
            }
        }
    }
    var argv: [String] = []
    var webOptions: [String] = []
    if name == "act" || name == "observe" {
        for field in WebReadRuntime.fields + ["expected_title"] where a[field] != nil {
            let option = "--" + field.replacingOccurrences(of: "_", with: "-")
            if field == "wait_for" || field == "expected_title" {
                guard let value = a[field] as? String, !value.isEmpty, !value.hasPrefix("-"),
                      value.utf8.count <= 512, !value.utf8.contains(0), field != "expected_title" || name == "act"
                else { return text("Invalid \(field).", true) }
                webOptions += [option, value]
            } else {
                guard let n = a[field] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), Int(n.stringValue) != nil
                else { return text("Invalid \(field).", true) }
                webOptions += [option, n.stringValue]
            }
        }
    }
    switch name {
    case "check":
        argv = ["check"]
        if let probe = a["probe_window"] {
            guard CFGetTypeID(probe as CFTypeRef) == CFBooleanGetTypeID() else { return text("probe_window must be boolean", true) }
            if on("probe_window") {
                guard a["permission"] as? String == "screen-recording",
                      Set(a.keys).isSubset(of: ["permission", "probe_window", "lane", "assert_no_contention"]) else {
                    return text("probe_window requires screen-recording and uses only the current focus binding.", true)
                }
                argv.append("--probe-window")
            }
        }
        if let permission = a["permission"] {
            guard let value = permission as? String, MacPermission(rawValue: value) != nil else {
                return text("permission must be accessibility, screen-recording or input-monitoring.", true)
            }
            argv += ["--permission", value]
        }
    case "apps", "cursor": argv = [name]
    case "windows":
        let allowed: Set<String> = ["app", "pid", "all", "allow_foreground", "allow_global", "assert_no_contention"]
        guard Set(a.keys).isSubset(of: allowed) else { return text("Unknown windows argument. Filter by app or pid.", true) }
        argv = ["windows"]
        if let pid = a["pid"] {
            guard let number = pid as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  let value = Int32(number.stringValue), value > 0 else { return text("windows pid must be a positive integer.", true) }
            argv += ["--pid", String(value)]
        }
        if let app = a["app"] {
            guard let name = app as? String, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return text("windows app must be a non-empty name or bundle ID.", true)
            }
            argv += ["--app", name]
        }
        if let all = a["all"] {
            guard CFGetTypeID(all as CFTypeRef) == CFBooleanGetTypeID() else { return text("windows all must be a boolean.", true) }
            if on("all") { argv.append("--all") }
        }
    case "focus_status":
        guard a.isEmpty else { return text("focus_status takes no arguments.", true) }
        argv = ["focus", "status"]
    case "focus":
        let allowed: Set<String> = ["action", "app", "pid", "window_id", "no_border", "lane"]
        guard Set(a.keys).isSubset(of: allowed) else { return text("Unknown focus argument.", true) }
        for key in ["action", "app"] where a[key] != nil && !(a[key] is String) {
            return text("focus \(key) must be a string.", true)
        }
        for key in ["pid", "window_id"] where a[key] != nil {
            guard let value = a[key] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
                  UInt32(value.stringValue).map({ $0 > 0 }) == true else {
                return text("focus \(key) must be a positive integer.", true)
            }
        }
        if let value = a["no_border"], CFGetTypeID(value as CFTypeRef) != CFBooleanGetTypeID() {
            return text("focus no_border must be a boolean.", true)
        }
        let action = a["action"] as? String ?? "status"
        guard ["start", "switch", "status", "stop"].contains(action) else { return text("focus action must be start, switch, status or stop.", true) }
        if action == "switch" {
            guard Set(a.keys).isSubset(of: ["action", "window_id", "lane"]), a["window_id"] != nil else { return text("focus switch requires only window_id.", true) }
        } else if action != "start" && !Set(a.keys).isSubset(of: ["action", "lane"]) {
            return text("Focus target and border options apply only to start.", true)
        }
        argv = ["focus", action]
        if let app = str("app") { argv += ["--app", app] }
        if let pid = str("pid") { argv += ["--pid", pid] }
        if let window = str("window_id") { argv += ["--window-id", window] }
        if on("no_border") { argv.append("--no-border") }
        if let lane = str("lane") { argv += ["--lane", lane] }
    case "lock":
        if on("unlock") { argv = ["unlock"] }
        else if on("status") || (a.isEmpty) { argv = ["lock", "--status"] }
        else {
            argv = ["lock"] + target(positional: false)
            if let t = str("window_title") { argv += ["--window-title", t] }
            if let w = str("window_id") { argv += ["--window-id", w] }
            if on("unsafe") { argv.append("--unsafe") }
        }
    case "screenshot":
        argv = ["screenshot", "--stdout", "--fast", "--quality", str("quality") ?? "0.6"]
        if let w = str("window") { argv += ["--window", w]; if let t = str("title") { argv += ["--title", t] } }
        else if let w = str("window_id") { argv += ["--window-id", w] }
        if let r = str("region") { argv += ["--region", r] }
        if let d = str("display") { argv += ["--display", d] }
        if let sc = str("scale") { argv += ["--scale", sc] }
        if let m = str("max_side") { argv += ["--max-side", m] }
        if on("diff") { argv.append("--diff") }
        argv += target(positional: false)
    case "observe":
        argv = ["observe"] + webOptions
        guard Set(a.keys).isSubset(of: Set(WebReadRuntime.fields + ["app", "pid", "background", "assert_no_contention", "allow_foreground",
                                        "allow_global", "lane", "max", "since", "wait_change_ms", "guard_refs", "snapshot", "delta",
                                        "controls_only", "hints"])),
              a["app"] == nil || a["pid"] == nil else { return text("Invalid observe target or option.", true) }
        if let app = a["app"] {
            guard let value = app as? String, !value.hasPrefix("-"), !value.utf8.contains(0),
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return text("Invalid observe app.", true) }
            argv.append(value)
        }
        if let raw = a["lane"] {
            guard let value = raw as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  case .success = LanePolicy.normalize(value) else { return text("Invalid observe lane.", true) }
        }
        for key in ["guard_refs", "delta", "controls_only", "hints", "snapshot", "background",
                    "assert_no_contention", "allow_foreground", "allow_global"] {
            guard let supplied = a[key] else { continue }
            guard let flag = supplied as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else {
                return text("observe \(key) must be a boolean.", true)
            }
        }
        if let raw = a["pid"] {
            guard let pid = MCPInputContract.integer(raw, in: 1...Int(Int32.max)) else { return text("Invalid observe pid.", true) }
            argv += ["--pid", String(pid)]
        }
        if let raw = a["max"] {
            let bounded = on("guard_refs") || on("delta") || on("controls_only") || on("hints")
            let upper = bounded ? ObservationDelta.maximumRows : Int(Int32.max)
            guard let limit = MCPInputContract.integer(raw, in: 1...upper) else { return text("Invalid observe max.", true) }
            argv += ["--max", String(limit)]
        }
        if let supplied = a["wait_change_ms"] {
            guard let ms = MCPInputContract.integer(supplied, in: 1...ObservationChangeWait.maximumMilliseconds),
                  on("delta"), a["since"] is String else {
                return text("observe wait_change_ms requires an integer in 1...2000, delta=true and since.", true)
            }
            argv += ["--wait-change-ms", String(ms)]
        }
        if on("guard_refs") { argv.append("--guard-refs") }
        if on("delta") { argv.append("--delta") }
        if on("controls_only") { argv.append("--controls-only") }
        if on("hints") { argv.append("--hints") }
        if let since = a["since"] {
            guard let token = since as? String, ObservationDelta.validSnapshotToken(token) else {
                return text("observe since must be a snapshot token.", true)
            }
            argv += ["--since", token]
        }
        if on("snapshot") { argv.append("--snapshot") }
    case "act":
        guard Set(a.keys).isSubset(of: Set(WebReadRuntime.fields + ["ref", "action", "text", "observe", "expected_title"])),
              let ref = a["ref"] as? String, CompactElementRef.parse(ref) != nil,
              a["action"] == nil || a["action"] is String else {
            return text("Invalid act fields. act requires a valid ref and a supported action.", true)
        }
        let action = a["action"] as? String ?? "press"
        argv = ["act", "--ref", ref, "--action", action] + webOptions
        if let supplied = a["observe"] {
            guard let flag = supplied as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else {
                return text("act observe must be a boolean.", true)
            }
            if flag.boolValue { argv.append("--observe") }
        }
        if action == "set_text" {
            guard let value = a["text"] as? String, !value.isEmpty, !value.utf8.contains(0) else {
                return text("act set_text requires nonempty text.", true)
            }
            argv += ["--", value]
        } else if action != "press" || a["text"] != nil {
            return text("act only accepts press without text or set_text with text.", true)
        }
    case "verify_text":
        guard Set(a.keys) == ["ref", "expected"],
              let ref = a["ref"] as? String, let expected = a["expected"] as? String,
              let request = GuardedTextRequest(ref: ref, expected: expected) else {
            return text("verify_text needs one complete guarded ref and expected string.", true)
        }
        argv = ["value", "--ref", request.ref.token, "--equals", "--", request.expected]
    case "dry_run":
        guard let ref = str("ref") else { return text("dry_run requires compact ref #N.", true) }
        argv = ["dry-run", "--ref", ref, "--action", str("action") ?? "press"]
        if let label = str("label") { argv += ["--label", label] }
    case "guide":
        guard let ref = str("ref") else { return text("guide requires compact ref #N.", true) }
        argv = ["guide", "--ref", ref]
        if let label = str("label") { argv += ["--label", label] }
        if on("circle") { argv.append("--circle") }
    case "batch": return mcpBatch((a["steps"] as? [String]) ?? [], continueOnError: on("continue_on_error"), allowGlobal: on("allowGlobal") || on("allow_global"))
    case "ax":
        argv = ["ax"] + target()
        for k in ["depth", "max", "focus"] { if let v = str(k) { argv += ["--\(k)", v] } }
        for k in ["compact", "menu", "text"] where on(k) { argv.append("--\(k)") }
    case "find", "click_element", "set_text", "scroll_to":
        let cmd = ["click_element": "click-el", "set_text": "set-text", "scroll_to": "scroll-to"][name] ?? name
        argv = [cmd] + target()
        for k in ["role", "title", "window", "index", "ref"] where k != "ref" || ["click_element", "set_text"].contains(name) { if let v = str(k) { argv += ["--\(k)", v] } }
        if on("contains") { argv.append("--contains") }
        if name == "set_text" {
            if let via = str("via") { argv += ["--via", via] }
            argv += ["--", str("text") ?? ""]
        }
    case "worker_status":
        guard Set(a.keys).isSubset(of: ["task_id"]) else { return text("worker_status only accepts task_id.", true) }
        argv = ["worker-status"]
        if let raw = a["task_id"] {
            guard let value = raw as? String, UUID(uuidString: value) != nil else { return text("Invalid task UUID.", true) }
            argv.append(value)
        }
    case "press":
        argv = ["press"] + target()
        for k in ["role", "title", "nth", "window"] { if let v = str(k) { argv += ["--\(k)", v] } }
        for k in ["list", "async"] where on(k) { argv.append("--\(k)") }
        if let raw = a["ax_timeout_ms"] {
            guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  n.doubleValue.isFinite, n.doubleValue.rounded(.towardZero) == n.doubleValue,
                  (250.0...10000.0).contains(n.doubleValue),
                  let async = a["async"] as? NSNumber, CFGetTypeID(async) == CFBooleanGetTypeID(), async.boolValue,
                  !on("list") else { return text("ax_timeout_ms requires async=true and integer 250...10000.", true) }
            argv += ["--ax-timeout-ms", String(n.intValue)]
        }
    case "range_control":
        guard Set(a.keys).isSubset(of: ["range_id", "expected_value", "set_value"]),
              let id = a["range_id"] as? String,
              (a["expected_value"] == nil) == (a["set_value"] == nil) else {
            return text("range_control requires exact range_id and paired expected_value/set_value.", true)
        }
        argv = ["range-control", "--range-id", id]
        if let old = a["expected_value"], let new = a["set_value"] {
            guard let x = old as? NSNumber, let y = new as? NSNumber,
                  CFGetTypeID(x) != CFBooleanGetTypeID(), CFGetTypeID(y) != CFBooleanGetTypeID(),
                  x.doubleValue.isFinite, y.doubleValue.isFinite else {
                return text("Range values must be finite numbers, not booleans.", true)
            }
            argv += ["--expected-value", String(x.doubleValue), "--set-value", String(y.doubleValue)]
        }
    case "web_choice":
        guard Set(a.keys) == ["group", "item", "before_title", "after_title"],
              let group = a["group"] as? String, let item = a["item"] as? String,
              let before = a["before_title"] as? String, let after = a["after_title"] as? String else {
            return text("web_choice requires exact group, item, before_title and after_title strings.", true)
        }
        argv = ["web-choice", "--web-group", group, "--item", item, "--before-title", before, "--after-title", after]
    case "table_rows":
        guard let table = MCPInputContract.tableArguments(a) else {
            return text("table_rows requires the exact table_id and one valid page, selection or scroll.", true)
        }
        argv = table
    case "file_panel":
        guard Set(a.keys).isSubset(of: ["location", "filename", "select_path", "row_select_path", "open_path", "expand_path", "confirm_path", "cancel", "assert_no_contention"]) else {
            return text("file_panel accepts only one action in the active focus session.", true)
        }
        argv = ["file-panel"]
        if let raw = a["cancel"] {
            guard let cancel = raw as? Bool else { return text("cancel must be boolean.", true) }
            if cancel { argv.append("--cancel") }
        }
        for key in ["location", "filename", "select_path", "row_select_path", "open_path", "expand_path", "confirm_path"] {
            if let raw = a[key] {
                guard let value = raw as? String, !value.isEmpty else { return text("Invalid file panel argument.", true) }
                argv += ["--" + key.replacingOccurrences(of: "_", with: "-"), value]
            }
        }
    case "select_popup_item":
        argv = ["select"] + target() + ["--popup", str("popup") ?? "", "--item", str("item") ?? ""]
        for k in ["timeout", "nth"] { if let v = str(k) { argv += ["--\(k)", v] } }
    case "wait_text":
        argv = ["wait-text"] + target() + [str("text") ?? ""]
        if let t = str("timeout") { argv += ["--timeout", t] }
        if on("gone") { argv.append("--gone") }
    case "click":
        if str("x") != nil || str("y") != nil {
            argv = ["click", str("x") ?? "", str("y") ?? ""] + target(positional: false)
        } else {
            argv = ["click"] + target(positional: false)
            for k in ["role", "title", "id", "ref"] { if let v = str(k) { argv += ["--\(k)", v] } }
            if on("contains") { argv.append("--contains") }
        }
        for k in ["right", "double"] where on(k) { argv.append("--\(k)") }
    case "run_plan":
        argv = ["plan"]
        if on("continue_on_error") || a["stop_on_error"] as? Bool == false { argv.append("--continue-on-error") }
        if let plan = str("plan") { argv += ["--json", plan] }
        else if let steps = a["steps"] {
            guard JSONSerialization.isValidJSONObject(["steps": steps]),
                  let data = try? JSONSerialization.data(withJSONObject: ["steps": steps, "stop_on_error": !(on("continue_on_error"))]),
                  let textPlan = String(data: data, encoding: .utf8) else {
                return text("run_plan requires plan JSON or a steps array.", true)
            }
            argv += ["--json", textPlan]
        } else {
            return text("run_plan requires plan JSON or a steps array.", true)
        }
    case "locate", "locate_click":
        guard a["text"] == nil || a["query"] == nil else { return text("Use either text or query.", true) }
        argv = [name == "locate" ? "locate" : "locate-click"] + target(positional: false)
        if a["pid"] != nil, let app = str("app") { argv += ["--app", app] }
        if let t = str("text") ?? str("query") { argv += ["--text", t] }
        for k in ["role", "title", "id", "window_title", "window_id", "expect_match"] {
            if let v = str(k) { argv += ["--" + k.replacingOccurrences(of: "_", with: "-"), v] }
        }
        for k in ["contains", "point", "buttons", "exact", "ax_only"] where on(k) {
            argv.append("--" + k.replacingOccurrences(of: "_", with: "-"))
        }
    case "drag":
        if let points = str("points") {
            argv = ["drag", "--points", points] + target(positional: false)
        } else {
            argv = ["drag", str("x") ?? "", str("y") ?? "", str("x2") ?? "", str("y2") ?? ""] + target(positional: false)
        }
        if let s = str("steps") { argv += ["--steps", s] }
        if let d = str("duration_ms") { argv += ["--duration-ms", d] }
    case "stroke":
        argv = ["stroke", "--points", str("points") ?? ""] + target(positional: false)
        if let s = str("steps") { argv += ["--steps", s] }
        if let d = str("duration_ms") { argv += ["--duration-ms", d] }
    case "type_text":
        argv = ["type"] + target(positional: false)
        if let w = str("window") { argv += ["--window", w] }
        argv += ["--", str("text") ?? ""]
    case "key": argv = ["key"] + ((a["keys"] as? [String]) ?? []) + target(positional: false)
    case "ocr":
        if let problem = ocrArgumentError(a) { return text(problem, true) }
        if on("one_shot") {
            do { return text(try OneShotOCR.call(a)) }
            catch { return text("ocr one_shot " + OneShotOCR.diagnostic(error), true) }
        }
        argv = ["ocr"]
        if let pid = a["pid"] as? NSNumber { argv += ["--pid", String(pid.int32Value)] }
        if let app = a["app"] as? String { argv += ["--app", app] }
        if let window = a["window_id"] as? NSNumber { argv += ["--window-id", String(window.uint32Value)] }
        if let r = str("region") { argv += ["--region", r] }
        if let l = str("lang") { argv += ["--lang", l] }
        if let q = str("query") { argv += ["--query", q] }
        if on("contains") { argv.append("--contains") }
        if on("private") { argv.append("--private") }
        if on("join_lines") { argv.append("--join-lines") }
        if on("fast") { argv.append("--fast") }
        if let threshold = str("min_confidence") { argv += ["--min-confidence", threshold] }
    case "dom":
        argv = ["dom", str("subcommand") ?? "status"]
        if let s = str("selector") { argv += ["--selector", s] }
        if let t = str("text") { argv += ["--text", t] }
        if let p = str("cdp_port") { argv += ["--cdp-port", p] }
        if on("safari") { argv.append("--safari") }
        if on("allow_eval") { argv.append("--allow-eval") }
        if let e = str("eval_js") { argv += ["--eval-js", e] }
    case "mobile":
        argv = ["mobile", str("subcommand") ?? "devices"]
        if let p = str("platform") { argv += ["--platform", p] }
        if let d = str("device") { argv += ["--device", d] }
        for k in ["x", "y", "x2", "y2"] { if let v = str(k) { argv += ["--\(k)", v] } }
        if let t = str("text") { argv += ["--text", t] }
        if let u = str("url") { argv += ["--url", u] }
        if let a = str("app") { argv += ["--bundle", a] }
    case "activate":
        argv = ["activate", str("app") ?? ""]
        if !on("allowGlobal") && !on("allow_global") { argv += target(positional: false) }
    case "live_stream_start":
        argv = ["stream", "start"]
        if let v = str("fps") { argv += ["--fps", v] }
        if let v = str("quality") { argv += ["--quality", v] }
        if let v = str("window_id") { argv += ["--window-id", v] }
        if let v = str("display") { argv += ["--display", v] }
        argv += target(positional: false)
    case "live_stream_stop":
        argv = ["stream", "stop"]
    case "live_stream_status":
        argv = ["stream", "status"]
    case "live_latest_frame":
        argv = ["stream", "frame", "--stdout"]
    case "checked_click":
        argv = ["checked-click", str("x") ?? "", str("y") ?? "", "--target", str("target") ?? ""] + target(positional: false)
        if a["pid"] != nil, let app = str("app") { argv += ["--app", app] }
        if let v = str("role") { argv += ["--role", v] }
        if let v = str("window_id") { argv += ["--window-id", v] }
        if let v = str("window_title") { argv += ["--window-title", v] }
        if let v = str("max_drift_pt") { argv += ["--max-drift-pt", v] }
        for k in ["right", "double"] where on(k) { argv.append("--\(k)") }
    case "xyzlcu":
        argv = (a["args"] as? [String]) ?? []
        if argv.contains("--stdout") { return text("Use the screenshot tool for image output.", true) }
        if let f = argv.first, f.hasPrefix("__") || ["mcp", "serve", "record", "replay", "batch", "doctor", "schedule", "schedule-serve", "schedule-service", "schedule-status", "schedule-history", "schedule-recover", "schedule-watch", "schedule-cancel", "schedule-archive", "schedule-archive-history"].contains(f) { return text("`\(f)` is unavailable over MCP", true) }
    default: return text("unknown tool: \(name)", true)
    }
    var common: [String] = []
    if on("background") { common.append("--background") }
    if on("allowGlobal") || on("allow_global") { common.append("--allow-global") }
    if on("allow_foreground") { common.append("--allow-foreground") }
    if on("assert_no_contention") { common.append("--assert-no-contention") }
    if let v = str("expect_front") { common += ["--expect-front", v] }
    if let lane = str("lane"), !argv.contains("--lane") { common += ["--lane", lane] }
    for k in ["hold", "via", "speed"] { if let v = str(k) { common += ["--\(k)", v] } }
    argv.insert(contentsOf: common, at: argv.firstIndex(of: "--") ?? argv.endIndex)
    let r = mcpRunSelf(argv)
    if (name == "screenshot" || name == "live_latest_frame"), r.code == 0 { return ["content": mcpImageContent(r), "isError": false] }
    var s = r.out
    if !r.err.isEmpty { s += (s.isEmpty ? "" : "\n") + r.err }
    if r.code != 0 { s += "\nexit code \(r.code)" }
    return text(s.isEmpty ? "ok" : s, r.code != 0)
}

func mcpServe() -> Never {
    // Updated only by the serialized main-thread handshake. Clients that
    // predate structured results keep the original text-only contract.
    var structuredReads = false
    func send(_ obj: [String: Any]) {
        guard var d = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return }
        d.append(0x0A); FileHandle.standardOutput.write(d)
    }
    // MCP 服务器本身就是常驻进程：没有守护进程时它自己当守护进程用（缓存、常驻截图流都生效）
    let setting = ProcessInfo.processInfo.environment["XYZLCU_DAEMON"]
    if setting != "1" && (namedAgentSession != nil || setting == "0" || connectDaemon(socketPath()).map({ close($0); return true }) != true) {
        daemonMode = true; envOverlay = ProcessInfo.processInfo.environment; watchApps()
    }
    func handleLine(_ data: Data) {
        guard let line = String(data: data, encoding: .utf8) else {
            send(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "invalid UTF-8"]]); return
        }
        guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let msg = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            send(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "parse error"]]); return
        }
        let method = msg["method"] as? String ?? ""
        guard let id = msg["id"] else { return }   // 通知（notifications/initialized 等）不回复
        let params = msg["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            let want = params["protocolVersion"] as? String ?? ""
            let pv = ["2024-11-05", "2025-03-26", "2025-06-18"].contains(want) ? want : "2025-06-18"
            structuredReads = MCPReadContract.supported(protocolVersion: pv)
            send(["jsonrpc": "2.0", "id": id, "result": [
                "protocolVersion": pv, "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "xyzlcu", "version": version],
                "instructions": "macOS GUI control. Focus and AX actions need Accessibility. To diagnose them, use check with permission=accessibility. For screenshot permission, use check with permission=screen-recording. Errors identify the responsible host. For control of the current app without moving the user’s pointer, use focus with action=start, then observe, set_text, press or scroll_to. Focus stays with that window when the user switches apps and rejects global input and pointer-event fallback. Use the read-only focus_status tool to inspect and focus with action=stop to release. For ordinary locks prefer PID targeting and AX. Locks are strict by default: one process/window, no activation, global HID or pasteboard fallback. Without a lock global input requires allowGlobal=true or an explicit app/pid verified frontmost before each event. Failed locks latch LOCK_FAILED until unlock or a successful lock. allowGlobal defaults false; allow_global is a legacy alias, and allow_foreground only relaxes an active lock; unsafe relaxes a lock. Use assert_no_contention to fail on observed frontmost/pointer changes; a global route also requires the intended target to be frontmost. Inspect verified and frontmostBefore/frontmostAfter; posted pid events may be ignored. Use screenshot only when needed (half-scale JPEG; max_side caps size). Ask before irreversible actions; stop at captchas."]])
        case "ping": send(["jsonrpc": "2.0", "id": id, "result": [:]])
        case "tools/list":
            let tools = mcpTools()
            let allowed: Set<String> = ["focus", "focus_status", "check", "screenshot", "observe", "apps", "windows", "cursor",
                "ax", "find", "click_element", "set_text", "press", "worker_status", "select_popup_item", "file_panel", "table_rows", "web_choice", "range_control", "scroll_to", "wait_text", "xyzlcu",
                "act", "dry_run", "guide", "verify_text", "locate", "locate_click"]
            let visible = namedAgentSession == nil ? tools : tools.filter { allowed.contains($0["name"] as? String ?? "") }
            let catalog = structuredReads ? visible.map(MCPReadContract.describe) : visible
            send(["jsonrpc": "2.0", "id": id, "result": ["tools": catalog]])
        case "tools/call":
            // A malformed selector or filter object must not turn into a call
            // with defaults against the current window.
            guard let name = params["name"] as? String, !name.isEmpty,
                  let arguments = (params["arguments"] ?? [String: Any]()) as? [String: Any] else {
                send(["jsonrpc": "2.0", "id": id, "error": [
                    "code": -32602, "message": "tools/call requires a name and, if supplied, an arguments object."]])
                return
            }
            let result = mcpCall(name, arguments)
            let checked = structuredReads ? MCPReadContract(rawValue: name)?.checked(result) : nil
            send(["jsonrpc": "2.0", "id": id, "result": checked ?? result])
        default:
            send(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "method not found: \(method)"]])
        }
    }
    // 后台线程读标准输入，主线程执行（主 runloop 要转，ScreenCaptureKit 回调和定时器才会到）
    Thread {
        var framer = MCPLineFramer()
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        func deliver(_ event: MCPLineFramer.Event) {
            DispatchQueue.main.sync {
                switch event {
                case .line(let data): handleLine(data)
                case .oversized:
                    send(["jsonrpc": "2.0", "id": NSNull(), "error": [
                        "code": -32000, "message": "MCP request exceeds 1048576 bytes"]])
                case .unterminated:
                    send(["jsonrpc": "2.0", "id": NSNull(), "error": [
                        "code": -32700, "message": "unterminated MCP request"]])
                }
            }
        }
        while true {
            let count = buffer.withUnsafeMutableBytes { read(STDIN_FILENO, $0.baseAddress, $0.count) }
            if count > 0 {
                framer.consume(Data(buffer.prefix(count)), emit: deliver)
            } else if count == 0 {
                framer.finish(emit: deliver)
                DispatchQueue.main.async { exit(0) }
                return
            } else if errno != EINTR {
                // A failed transport cannot authorize any partial request.
                DispatchQueue.main.async { exit(1) }
                return
            }
        }
    }.start()
    RunLoop.main.run()
    exit(0)
}

// MARK: - 入口
let top = Array(CommandLine.arguments.dropFirst())
let errOut: (String) -> Void = { FileHandle.standardError.write(($0 + "\n").data(using: .utf8)!) }
// Structured flags cannot enter a lifecycle/MCP path before profile enforcement.
do {
    try validateAgentEnvironment()
    if namedAgentSession != nil, top.first == "serve" {
        try refuseFocusScope("Named sessions use direct CLI or an independent MCP process, not a shared daemon.")
    }
} catch let e as XErr { errOut("error: " + e.msg); exit(e.code) }
  catch { errOut("error: \(error)"); exit(6) }
if top.contains(where: { ["--assurance", "--consumer", "--request-fd", "--proof-protocol", "--hmac-key-fd"].contains($0) }) {
    exit(runMain(top, stdinText: { "" }, err: errOut))
}
if top == [OneShotOCR.entry] {
    exit(OneShotOCR.runWorker())
}
if top.first == "__focus-border" {
    guard top.count == 2 else { exit(1) }
    exit(runFocusBorderHelper(session: top[1]))
}
if top.first == "__target-mark" {
    exit(runTargetMarkHelper(Array(top.dropFirst())))
}
if top.first == "__cursor-mark" {
    exit(runCursorMarkHelper())
}
if top.first == "__keyboard-mark" {
    exit(runKeyboardMarkHelper())
}
if top.first == "serve" {
    let rest = Array(top.dropFirst())
    if rest.contains("--stop") { exit(stopDaemon()) }
    if rest.contains("--status") {
        guard let r = daemonRequest(["__status"]) else { out(["running": false, "socket": socketPath()]); exit(0) }
        FileHandle.standardOutput.write(Data(r.out.utf8)); FileHandle.standardError.write(Data(r.err.utf8)); exit(r.code)
    }
    if rest.contains("--background") || rest.contains("-d") { exit(serveBackground()) }
    if let bad = rest.first { errOut("error: serve 不认识 \(bad)（可用 --background / --status / --stop）"); exit(1) }
    do { try serve() } catch let e as XErr { errOut("error: " + e.msg); exit(e.code) } catch { exit(1) }
}
if ProcessInfo.processInfo.environment["XYZLCU_SCHEDULED_SESSION"] != nil { signal(SIGPIPE, SIG_IGN) }
if let verb = top.first, ["schedule", "schedule-serve", "schedule-service", "schedule-status", "schedule-history", "schedule-recover", "schedule-watch", "schedule-cancel", "schedule-archive", "schedule-archive-history"].contains(verb) {
    do { exit(try verb == "schedule" ? runScheduler(top) : verb == "schedule-serve" ? runSchedulerStream(top) : verb == "schedule-service" ? runSchedulerService(top) : runSchedulerHistory(top)) }
    catch let error as XErr { out(["ok": false, "error": error.msg, "code": error.policyCode.map { $0 as Any } ?? Int(error.code)]); exit(error.code) }
    catch { out(["ok": false, "error": String(describing: error)]); exit(6) }
}
if top.first == "doctor" { exit(runMCPDoctor(Array(top.dropFirst()))) }
if top.first == "update" { exit(runUpdateCommand(Array(top.dropFirst()), invokedAsUpgrade: false)) }
if top.first == "upgrade" { exit(runUpdateCommand(Array(top.dropFirst()), invokedAsUpgrade: true)) }
if top.first == "cache" { exit(runCacheCommand(Array(top.dropFirst()))) }
if top.first == "mcp" { mcpServe() }
let daemonEnv = ProcessInfo.processInfo.environment["XYZLCU_DAEMON"]
// record / replay 运行时间长，总在当前进程里执行，不占用守护进程
let localIdentityCommands: Set<String> = ["capabilities", "identity-observe", "identity-check", "open-app", "bind-window"]
if namedAgentSession == nil, daemonEnv != "0", let verb = top.first,
   !["help", "-h", "--help", "record", "replay", "mcp-config", "selftest", "doctor", "update", "upgrade", "agent-control", "emergency-stop", "bench", "live"].contains(verb),
   !localIdentityCommands.contains(verb),
   !top.contains(where: { ["--assurance", "--consumer", "--request-fd", "--proof-protocol", "--hmac-key-fd", "--thumbnails", "--show-all"].contains($0) }) {
    if let code = forward(top) { exit(code) }
    // 常驻守护进程：没有守护进程在运行时，第一条命令顺手在后台把它拉起来，然后把这条命令也交给它执行，
    // 之后的命令直接走守护进程（省掉每次启动 Swift 主程序的开销）。XYZLCU_AUTOSTART=0 关闭。
    // 守护进程继承启动它的进程的授权（辅助功能 / 录屏），所以只在当前进程两项都有授权时才拉起。
    if namedAgentSession == nil, daemonEnv != "0", ProcessInfo.processInfo.environment["XYZLCU_AUTOSTART"] != "0",
       lockHolder(socketPath()) == nil, connectDaemon(socketPath()) == nil,
       AXIsProcessTrusted(), CGPreflightScreenCaptureAccess(), serveBackground(quiet: true) == 0 {
        if let code = forward(top) { exit(code) }
    }
    if daemonEnv == "1" { errOut("error: 守护进程没有运行（先执行 xyzlcu serve --background）"); exit(5) }
}
exit(runMain(top, stdinText: { consumedStdin ?? String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? "" }, err: errOut))
