"use strict";
(() => {
    const bound = new Map();
    let port = null;
    let latest = null;
    let busy = false;
    let bindingBusy = false;
    let probeReceipt = null;
    let routeEpoch = 0;
    const nativeID = "com.xyztech.xyzlcu.weblab";
    async function identifyNative() {
        const version = browser.runtime.getManifest().version;
        if (typeof version !== "string" ||
            !/^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$/.test(version)) {
            return {code:"NATIVE_IDENTITY_UNAVAILABLE"};
        }
        const [major, minor, patch] = version.split(".").map(Number);
        if (major >= 9999) return {code:"NATIVE_IDENTITY_UNAVAILABLE"};
        const expectedNative = `${major + 1}.${minor}.${patch}`;
        const requestId = crypto.randomUUID();
        let timer;
        try {
            const receipt = await Promise.race([
                browser.runtime.sendNativeMessage(nativeID,{kind:"lab-identify",version:1,requestId}),
                new Promise((_,reject) => { timer=setTimeout(() => reject(new Error("identity timeout")),5000); })
            ]);
            if (!receipt || receipt.code !== "LAB_NATIVE_IDENTITY" || receipt.version !== 1 ||
                receipt.requestId !== requestId || receipt.extensionId !== nativeID + ".Extension" ||
                receipt.manifestVersion !== version || receipt.nativeMarketingVersion !== expectedNative ||
                receipt.nativeBuildVersion !== expectedNative || receipt.verified !== false) {
                return {code:"NATIVE_IDENTITY_MISMATCH",browserManifestVersion:version};
            }
            return {code:"NATIVE_IDENTITY_MATCH",browserManifestVersion:version,nativeVersion:expectedNative};
        } catch (_) {
            return {code:"NATIVE_IDENTITY_UNAVAILABLE",browserManifestVersion:version};
        } finally { clearTimeout(timer); }
    }
    // A port object alone is not proof of native delivery. A popup may
    // explicitly open a diagnostic port without binding any webpage.
    function ensurePort() {
        if (port) return true;
        try {
            const connected = browser.runtime.connectNative(nativeID);
            port = connected;
            probeReceipt = null;
            connected.onDisconnect.addListener(() => {
                if (port === connected) {
                    port = null; bound.clear(); probeReceipt = null; routeEpoch++;
                }
            });
            connected.onMessage.addListener(message => {
                if (port === connected) return receiveNative(message, connected);
            });
            return true;
        } catch (_) {
            port = null; bound.clear(); probeReceipt = null; routeEpoch++;
            return false;
        }
    }
    const uuid = value => typeof value === "string" &&
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
    function payload(message) {
        if (!message || typeof message !== "object" || Array.isArray(message)) return null;
        if (Object.hasOwn(message, "name") && typeof message.name !== "string") return null;
        if (Object.hasOwn(message, "userInfo")) {
            if (Object.keys(message).some(k => k !== "name" && k !== "userInfo")) return null;
            const nested = message.userInfo;
            return nested && typeof nested === "object" && !Array.isArray(nested) ? nested : null;
        }
        const {name, ...body} = message;
        return body;
    }
    // A toolbar interaction authorizes exactly one existing lab document.
    browser.runtime.onMessage.addListener((message, sender, reply) => {
        const popup = browser.runtime.getURL("popup.html");
        if (sender.id !== browser.runtime.id || sender.url !== popup || sender.tab || !message) return false;
        (async () => {
            if (message.kind === "lab-status") return {receipt: latest, target: Array.from(bound.values())[0] || null, nativeConnected: port !== null, transportProbe: probeReceipt};
            if (message.kind === "lab-connect-diagnostic") {
                if (bindingBusy || busy) return {code:"BINDING_BUSY"};
                bindingBusy = true;
                try {
                    const identity = await identifyNative();
                    if (identity.code !== "NATIVE_IDENTITY_MATCH") return identity;
                    return ensurePort() ? {code:"PORT_OBJECT_CREATED", deliveryVerified:false} :
                        {code:"NATIVE_PORT_UNAVAILABLE", deliveryVerified:false};
                } finally { bindingBusy = false; }
            }
            if (message.kind === "lab-identify") {
                if (bindingBusy || busy) return {code:"BINDING_BUSY"};
                return await identifyNative();
            }
            if (message.kind === "lab-revoke") {
                if (bindingBusy) return {code:"BINDING_BUSY"};
                const old = Array.from(bound.values());
                bound.clear(); routeEpoch++;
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
                const epoch = routeEpoch;
                const nativeIdentity = await identifyNative();
                if (nativeIdentity.code !== "NATIVE_IDENTITY_MATCH") return nativeIdentity;
                const live = await browser.tabs.get(tab.id);
                const current = await browser.tabs.query({active:true,currentWindow:true});
                if (routeEpoch !== epoch || current.length !== 1 || current[0].id !== tab.id ||
                    current[0].windowId !== tab.windowId || current[0].url !== tab.url ||
                    live.id !== tab.id || live.url !== tab.url || live.windowId !== tab.windowId) {
                    return {code:"TARGET_CHANGED"};
                }
                const target = await browser.tabs.sendMessage(tab.id, {kind:"lab-bind",tabId:tab.id,windowId:tab.windowId}, {frameId:0});
                if (routeEpoch !== epoch || !target || target.url !== tab.url ||
                    target.tabId !== tab.id || target.windowId !== tab.windowId ||
                    !uuid(target.documentToken)) return {code:"BINDING_REFUSED"};
                const confirmed = await browser.tabs.get(tab.id);
                const selected = await browser.tabs.query({active:true,currentWindow:true});
                if (routeEpoch !== epoch || selected.length !== 1 ||
                    selected[0].id !== tab.id || selected[0].windowId !== tab.windowId ||
                    selected[0].url !== tab.url || confirmed.id !== tab.id ||
                    confirmed.url !== tab.url || confirmed.windowId !== tab.windowId)
                    return {code:"TARGET_CHANGED"};
                if (!ensurePort()) return {code:"NATIVE_PORT_UNAVAILABLE"};
                bound.set(tab.id,target);
                latest = null;
                return {target, nativeConnected:port !== null, nativeIdentity};
            } finally { bindingBusy = false; }
        })().then(reply, () => reply({code:"POPUP_OPERATION_FAILED"}));
        return true;
    });
    browser.tabs.onRemoved.addListener(id => { routeEpoch++; bound.delete(id); });
    browser.tabs.onUpdated.addListener((id, change) => {
        if (change.status === "loading" || change.url) { routeEpoch++; bound.delete(id); }
    });
    async function receiveNative(message, sourcePort) {
        // Apple delivers an app message on this native-only port. Accept a
        // narrowly typed payload; unrecognized envelopes cause no action.
        const body = payload(message);
        if (!body || sourcePort !== port) return;
        // Diagnostic receipt is separate from text receipts, contains no
        // tab or field data, and never invokes a content script.
        if (Object.hasOwn(body,"probeId")) {
            if (Object.keys(body).length === 1 && uuid(body.probeId) &&
                (message.name === undefined || message.name === "xyzlcu.lab.probe.v1")) {
                probeReceipt = {code:"NATIVE_PORT_PROBE_RECEIVED",probeId:body.probeId,
                    manifestVersion:browser.runtime.getManifest().version};
            }
            return;
        }
        const raw = body.requestJSON;
        if (Object.keys(body).length !== 1 || typeof raw !== "string" || raw.length > 24000) return;
        let request;
        try { request = JSON.parse(raw); } catch (_) { return; }
        if (!XYZLCULab.validRequest(request)) { latest = XYZLCULab.result(request,"INVALID_REQUEST"); return; }
        const expectedName = request.operation === "verifyText" ? "xyzlcu.lab.verify.v1" : "xyzlcu.lab.replace.v1";
        if (message.name !== undefined && message.name !== expectedName) {
            latest = XYZLCULab.result(request,"INVALID_MESSAGE_NAME"); return;
        }
        if (busy) { latest = XYZLCULab.result(request,"BUSY"); return; }
        busy = true;
        let dispatchAttempted = false;
        try {
            const target = bound.get(request.target.tabId);
            if (!target || !Object.keys(target).every(k => target[k] === request.target[k])) {
                latest = XYZLCULab.result(request,"TARGET_NOT_AUTHORIZED"); return;
            }
            const live = await browser.tabs.get(target.tabId);
            if (bound.get(target.tabId) !== target || sourcePort !== port ||
                live.url !== target.url || live.windowId !== target.windowId) {
                bound.delete(target.tabId); latest = XYZLCULab.result(request,"TARGET_CHANGED"); return;
            }
            const kind = request.operation === "verifyText" ? "lab-verify" : "lab-replace";
            dispatchAttempted = request.operation === "replaceText";
            const receipt = await browser.tabs.sendMessage(target.tabId,{kind,request},{frameId:0});
            latest = sourcePort === port && bound.get(target.tabId) === target &&
                receipt?.requestId === request.requestId ? receipt :
                XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,request.operation === "replaceText");
        } catch (_) { latest = XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,dispatchAttempted); }
        finally { busy = false; }
    }
})();
