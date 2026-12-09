"use strict";
const copy = {
    en: {
        eyebrow:"XYZLCU / SAFARI",intro:"Local, explicitly authorized webpage control.",statusLabel:"Extension state",
        settings:"Open Safari Settings",refresh:"Refresh state",setup:"Setup checklist",
        step1:"Enable the extension",desc1:"Review the XYZLCU entry in Safari Extensions settings.",
        step2:"Authorize the owned test page",desc2:"Grant access to the local loopback fixture only.",
        step3:"Verify before editing",desc3:"Use the popup to match native identity, probe UUID and exact document binding.",
        boundary:"Development lab · no production website, file input or submission",
        checking:"Checking…",checkingDetail:"Reading Safari's extension state.",enabled:"Extension enabled",
        enabledDetail:"Safari reports the extension enabled. Website access and native delivery are separate checks.",
        disabled:"Extension disabled",disabledDetail:"Use Safari Settings to review and explicitly enable the extension.",
        unknown:"State unavailable",unknownDetail:"Safari has not provided a reliable state. Inspect settings or refresh.",
        requested:"Settings request sent. Check Safari Settings; this does not grant access.",
        unavailable:"Settings request unavailable. Inspect Safari before trying again.",
        bridge:"Native connection unavailable. Use the signed containing app."
    },
    zh: {
        eyebrow:"XYZLCU / SAFARI",intro:"仅操作明确授权的本地测试网页。",statusLabel:"扩展状态",
        settings:"打开 Safari 设置",refresh:"刷新状态",setup:"配置步骤",
        step1:"启用扩展",desc1:"在 Safari 扩展设置中核对 XYZLCU 项目。",
        step2:"授权自有测试页",desc2:"仅允许访问本地回环测试页面。",
        step3:"编辑前验证",desc3:"在扩展弹窗中核对原生版本、探针 UUID 和准确文档绑定。",
        boundary:"开发实验模块 · 不操作生产网站、文件上传或表单提交",
        checking:"正在检查…",checkingDetail:"正在读取 Safari 扩展状态。",enabled:"扩展已启用",
        enabledDetail:"Safari 报告扩展已启用。网站访问权限及原生消息送达仍须独立确认。",
        disabled:"扩展未启用",disabledDetail:"请在 Safari 设置中核对并自行启用扩展。",
        unknown:"状态未知",unknownDetail:"Safari 未返回可靠状态。请查看设置或刷新状态。",
        requested:"已发送设置打开请求。请查看 Safari 设置；此操作不会授予权限。",
        unavailable:"设置打开请求不可用。请先检查 Safari，不要盲目重试。",
        bridge:"原生连接不可用。请使用已签名的宿主应用。"
    }
};
let language = (navigator.language || "").toLowerCase().startsWith("zh") ? "zh" : "en";
let extensionState = "checking";
let settingsState = "";
const el = id => document.getElementById(id);
function render() {
    const c = copy[language];
    document.documentElement.lang = language === "zh" ? "zh-CN" : "en";
    for (const node of document.querySelectorAll("[data-label]")) node.textContent = c[node.dataset.label];
    el("language").textContent = language === "zh" ? "EN" : "中文";
    el("language").setAttribute("aria-label",language === "zh" ? "切换至英语" : "Switch to Chinese");
    el("state-title").textContent = c[extensionState];
    el("state-detail").textContent = c[extensionState+"Detail"];
    el("state-dot").dataset.state = extensionState;
    el("refresh").disabled = extensionState === "checking";
    el("settings-result").textContent = settingsState ? c[settingsState] : "";
}
function resumeState() {
    extensionState = "checking";
    el("open-settings").disabled = false;
    render();
}
function show(enabled, _useSettings) {
    extensionState = typeof enabled === "boolean" ? (enabled ? "enabled" : "disabled") : "unknown";
    render();
}
function showVersion(version) {
    el("native-version").textContent = typeof version === "string" && /^[0-9.]+$/.test(version) ? "Native " + version : "";
}
function showSettingsResult(completed) {
    settingsState = completed === true ? "requested" : "unavailable";
    el("open-settings").disabled = false;
    render();
}
function send(kind) {
    try { webkit.messageHandlers.controller.postMessage(kind); return true; }
    catch (_) { settingsState = "bridge"; return false; }
}
el("language").addEventListener("click",()=>{ language=language==="zh"?"en":"zh"; render(); });
el("refresh").addEventListener("click",()=>{
    extensionState="checking";
    if (!send("refresh-state")) extensionState="unknown";
    render();
});
el("open-settings").addEventListener("click",()=>{
    el("open-settings").disabled=true;
    settingsState="";
    if (!send("open-preferences")) el("open-settings").disabled=false;
    render();
});
render();
