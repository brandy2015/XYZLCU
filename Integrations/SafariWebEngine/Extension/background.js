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
    // Safari MV3 may unload this background page at any time. Keep bounded,
    // metadata-only evidence in browser-session memory, never an authorization,
    // document token, tab/window ID, URL, field ID or actual/expected text.
    // Do not use storage.local, keepalive tricks or automatic reconnection.
    const journalKey = "xyzlcu-lab-receipts-v1";
    const journalTTL = 600000;
    const journalCapacity = 128;
    const receiptCodes = new Set([
        "VERIFIED_DOM_VALUE", "UNCHANGED", "VALUE_MISMATCH", "STALE_VALUE",
        "TARGET_NOT_AUTHORIZED", "TARGET_CHANGED", "INVALID_REQUEST",
        "REPLAY_REFUSED", "SESSION_CAPACITY", "DOM_BUDGET", "FIELD_NOT_UNIQUE",
        "FIELD_NOT_EDITABLE", "TEXT_NOT_REPRESENTABLE", "SETTER_UNAVAILABLE",
        "VERIFICATION_UNAVAILABLE", "OUTCOME_UNCERTAIN"
    ]);
    const exactKeys = (value, names) => !!value && typeof value === "object" &&
        !Array.isArray(value) && Object.keys(value).length === names.length &&
        names.every(key => Object.hasOwn(value,key));
    function validReceipt(receipt, requestId, operation) {
        if (!exactKeys(receipt,["version","requestId","code","verified","changed","dispatched"]) ||
            receipt.version !== 1 || receipt.requestId !== requestId || !receiptCodes.has(receipt.code) ||
            ["verified","changed","dispatched"].some(key => typeof receipt[key] !== "boolean")) return false;
        if (receipt.verified) {
            if (operation === "verifyText") return receipt.code === "VERIFIED_DOM_VALUE" && !receipt.changed && !receipt.dispatched;
            return (receipt.code === "UNCHANGED" && !receipt.changed && !receipt.dispatched) ||
                (receipt.code === "VERIFIED_DOM_VALUE" && receipt.changed && receipt.dispatched);
        }
        return !receipt.changed && (operation === "replaceText" || !receipt.dispatched) &&
            !["VERIFIED_DOM_VALUE","UNCHANGED"].includes(receipt.code) &&
            (!receipt.dispatched || receipt.code === "OUTCOME_UNCERTAIN");
    }
    function validEntry(entry) {
        return exactKeys(entry,["requestId","operation","createdAt","expiresAt","phase","receipt"]) &&
            uuid(entry.requestId) && ["replaceText","verifyText"].includes(entry.operation) &&
            Number.isSafeInteger(entry.createdAt) && entry.createdAt >= 0 &&
            entry.expiresAt === entry.createdAt + journalTTL &&
            ((entry.phase === "prepared" && entry.receipt === null) ||
             (entry.phase === "completed" && validReceipt(entry.receipt,entry.requestId,entry.operation)));
    }
    async function readJournal() {
        const area = browser.storage?.session;
        if (!area || typeof area.get !== "function" || typeof area.set !== "function") throw new Error("session storage unavailable");
        const result = await area.get(journalKey);
        const entries = Object.hasOwn(result,journalKey) ? result[journalKey] : [];
        if (!Array.isArray(entries) || entries.length > journalCapacity ||
            !entries.every(validEntry) || new Set(entries.map(entry => entry.requestId)).size !== entries.length) {
            throw new Error("invalid journal");
        }
        const now = Date.now();
        // A backward clock jump must not prolong a receipt's admission lifetime.
        if (entries.some(entry => entry.createdAt > now)) throw new Error("journal clock moved backwards");
        return {area,observedAt:now,entries:entries.filter(entry => entry.expiresAt > now)};
    }
    function sameEntry(left,right) {
        return !!left && !!right &&
            ["requestId","operation","createdAt","expiresAt","phase"].every(key => left[key] === right[key]) &&
            (left.receipt === null ? right.receipt === null : right.receipt !== null &&
                ["version","requestId","code","verified","changed","dispatched"].every(key =>
                    left.receipt[key] === right.receipt[key]));
    }
    async function storeJournal(area,entries,expected) {
        await area.set({[journalKey]:entries});
        const observed = await readJournal();
        const retained = entries.filter(entry => entry.expiresAt > observed.observedAt);
        const match = observed.entries.find(entry => entry.requestId === expected.requestId);
        if (!sameEntry(match,expected) || observed.entries.length !== retained.length ||
            !retained.every((entry,index) => sameEntry(observed.entries[index],entry))) {
            throw new Error("journal readback mismatch");
        }
    }
    async function prepareJournal(request) {
        const {area,entries} = await readJournal();
        if (entries.some(entry => entry.requestId === request.requestId)) return {code:"REPLAY_REFUSED"};
        if (entries.length >= journalCapacity) return {code:"RECEIPT_JOURNAL_CAPACITY"};
        const createdAt = Date.now();
        const entry = {requestId:request.requestId,operation:request.operation,createdAt,
            expiresAt:createdAt+journalTTL,phase:"prepared",receipt:null};
        await storeJournal(area,[...entries,entry],entry);
        return {entry};
    }
    async function finishJournal(prepared,receipt) {
        if (!validReceipt(receipt,prepared.requestId,prepared.operation)) throw new Error("invalid receipt");
        const {area,entries} = await readJournal();
        const current = entries.find(entry => entry.requestId === prepared.requestId);
        if (!sameEntry(current,prepared)) throw new Error("journal entry changed");
        const completed = {...prepared,phase:"completed",receipt};
        await storeJournal(area,entries.map(entry => entry === current ? completed : entry),completed);
    }
    async function journalStatus() {
        try {
            const {entries} = await readJournal();
            // Historical evidence only. Prepared means possible dispatch, NOT
            // proof of no mutation or permission to replay. A completed receipt
            // is a past observation, not a current DOM or save guarantee.
            return {available:true,count:entries.length,recentReceipts:entries.slice(-8).map(entry =>
                entry.phase === "completed" ? {...entry,historical:true} :
                {requestId:entry.requestId,operation:entry.operation,createdAt:entry.createdAt,
                    expiresAt:entry.expiresAt,phase:"prepared",historical:true,
                    code:"OUTCOME_UNCERTAIN",verified:false,dispatchMayHaveOccurred:entry.operation === "replaceText"})};
        } catch (_) {
            return {available:false,code:"RECEIPT_JOURNAL_UNAVAILABLE",recentReceipts:[]};
        }
    }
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
            if (message.kind === "lab-status") {
                const transactionJournal = await journalStatus();
                return {receipt: latest, target: Array.from(bound.values())[0] || null,
                    nativeConnected: port !== null, transportProbe: probeReceipt, transactionJournal};
            }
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
        let prepared = null;
        let finalReceipt = null;
        try {
            const target = bound.get(request.target.tabId);
            if (!target || !Object.keys(target).every(k => target[k] === request.target[k])) {
                finalReceipt = XYZLCULab.result(request,"TARGET_NOT_AUTHORIZED"); return;
            }
            const live = await browser.tabs.get(target.tabId);
            if (bound.get(target.tabId) !== target || sourcePort !== port ||
                live.url !== target.url || live.windowId !== target.windowId) {
                if (bound.get(target.tabId) === target) bound.delete(target.tabId);
                finalReceipt = XYZLCULab.result(request,"TARGET_CHANGED"); return;
            }
            // Commit only metadata before a possibly mutating dispatch.
            // If the context dies after this write, the prepared evidence is
            // explicitly uncertain. A new context never restores the binding.
            try {
                const admission = await prepareJournal(request);
                if (!admission.entry) {
                    finalReceipt = XYZLCULab.result(request,admission.code); return;
                }
                prepared = admission.entry;
            } catch (_) {
                finalReceipt = XYZLCULab.result(request,"RECEIPT_JOURNAL_UNAVAILABLE"); return;
            }
            // Storage IPC can suspend execution; recheck the exact live target
            // before dispatch, including a revocation or disconnect during it.
            const confirmed = await browser.tabs.get(target.tabId);
            if (bound.get(target.tabId) !== target || sourcePort !== port ||
                confirmed.id !== target.tabId || confirmed.url !== target.url || confirmed.windowId !== target.windowId) {
                if (bound.get(target.tabId) === target) bound.delete(target.tabId);
                finalReceipt = XYZLCULab.result(request,"TARGET_CHANGED"); return;
            }
            const kind = request.operation === "verifyText" ? "lab-verify" : "lab-replace";
            dispatchAttempted = request.operation === "replaceText";
            const receipt = await browser.tabs.sendMessage(target.tabId,{kind,request},{frameId:0});
            finalReceipt = sourcePort === port && bound.get(target.tabId) === target &&
                validReceipt(receipt,request.requestId,request.operation) ? receipt :
                XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,dispatchAttempted);
        } catch (_) {
            finalReceipt = XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,dispatchAttempted);
        } finally {
            if (!finalReceipt) finalReceipt = XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,dispatchAttempted);
            if (prepared) {
                try { await finishJournal(prepared,finalReceipt); }
                catch (_) {
                    // A completed result may have been lost or its publication
                    // may have succeeded before an error. Never replay the write.
                    finalReceipt = XYZLCULab.result(request,"OUTCOME_UNCERTAIN",false,false,dispatchAttempted);
                }
            }
            latest = finalReceipt;
            busy = false;
        }
    }
})();
