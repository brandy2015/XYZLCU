"use strict";
(() => {
    const bound = new Map();
    let port = null;
    let latest = null;
    let busy = false;
    let bindingBusy = false;
    // A toolbar interaction authorizes exactly one existing lab document.
    browser.runtime.onMessage.addListener((message, sender, reply) => {
        const popup = browser.runtime.getURL("popup.html");
        if (sender.id !== browser.runtime.id || sender.url !== popup || sender.tab || !message) return false;
        (async () => {
            if (message.kind === "lab-status") return {receipt: latest, target: Array.from(bound.values())[0] || null, nativeConnected: port !== null};
            if (message.kind === "lab-revoke") {
                if (bindingBusy) return {code:"BINDING_BUSY"};
                const old = Array.from(bound.values());
                bound.clear();
                for (const target of old) {
                    try { await browser.tabs.sendMessage(target.tabId, {kind:"lab-revoke"}, {frameId:0}); } catch (_) {}
                }
                return {revoked:true};
            }
            if (message.kind !== "lab-bind") return {code:"INVALID_POPUP_REQUEST"};
            if (busy || bindingBusy || bound.size !== 0) return {code:"REVOKE_EXISTING_BINDING_FIRST"};
            bindingBusy = true;
            try {
                const tabs = await browser.tabs.query({active:true,currentWindow:true});
                if (tabs.length !== 1 || !XYZLCULab.labURL(tabs[0].url)) return {code:"NOT_A_LAB_TAB"};
                const tab = tabs[0];
                const target = await browser.tabs.sendMessage(tab.id, {kind:"lab-bind",tabId:tab.id,windowId:tab.windowId}, {frameId:0});
                if (!target || target.url !== tab.url || target.tabId !== tab.id || target.windowId !== tab.windowId) return {code:"BINDING_REFUSED"};
                bound.set(tab.id,target);
                latest = null;
                if (!port) {
                    try {
                        const connected = browser.runtime.connectNative("com.xyztech.xyzlcu.weblab");
                        port = connected;
                        connected.onDisconnect.addListener(() => {
                            if (port === connected) { port = null; bound.clear(); }
                        });
                        connected.onMessage.addListener(message => {
                            if (port === connected) return receiveNative(message);
                        });
                    } catch (_) { port = null; bound.clear(); return {code:"NATIVE_PORT_UNAVAILABLE"}; }
                }
                return {target, nativeConnected:port !== null};
            } finally { bindingBusy = false; }
        })().then(reply, () => reply({code:"POPUP_OPERATION_FAILED"}));
        return true;
    });
    browser.tabs.onRemoved.addListener(id => bound.delete(id));
    browser.tabs.onUpdated.addListener((id, change) => {
        if (change.status === "loading" || change.url) bound.delete(id);
    });
    async function receiveNative(message) {
        // Apple delivers an app message on this native-only port. Accept a
        // narrowly typed payload; unrecognized envelopes cause no action.
        const raw = message?.userInfo?.requestJSON ?? message?.requestJSON;
        if (typeof raw !== "string" || raw.length > 24000) return;
        let request;
        try { request = JSON.parse(raw); } catch (_) { return; }
        if (!XYZLCULab.validRequest(request)) { latest = XYZLCULab.result(request,"INVALID_REQUEST"); return; }
        if (busy) { latest = XYZLCULab.result(request,"BUSY"); return; }
        busy = true;
        try {
            const target = bound.get(request.target.tabId);
            if (!target || !Object.keys(target).every(k => target[k] === request.target[k])) {
                latest = XYZLCULab.result(request,"TARGET_NOT_AUTHORIZED"); return;
            }
            const live = await browser.tabs.get(target.tabId);
            if (bound.get(target.tabId) !== target || !port ||
                live.url !== target.url || live.windowId !== target.windowId) {
                bound.delete(target.tabId); latest = XYZLCULab.result(request,"TARGET_CHANGED"); return;
            }
            const kind = request.operation === "verifyText" ? "lab-verify" : "lab-replace";
            const receipt = await browser.tabs.sendMessage(target.tabId,{kind,request},{frameId:0});
            latest = receipt?.requestId === request.requestId ? receipt : XYZLCULab.result(request,"OUTCOME_UNCERTAIN");
        } catch (_) { latest = XYZLCULab.result(request,"OUTCOME_UNCERTAIN"); }
        finally { busy = false; }
    }
})();
