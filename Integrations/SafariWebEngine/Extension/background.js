"use strict";
(() => {
    const bound = new Map();
    let port = null;
    let latest = null;
    let busy = false;
    let bindingBusy = false;
    let probeReceipt = null;
    let routeEpoch = 0;
    let activeRequest = null;
    let mirrorConfigured = false;
    let latestMirror = null;
    const contextId = crypto.randomUUID();
    const journal = XYZLCUReceiptJournal.create(contextId);
    const nativeID = "com.xyztech.xyzlcu.weblab";
    async function bounded(promise, milliseconds, failure = new Error("Transport deadline")) {
        let timer;
        try {
            return await Promise.race([promise,new Promise((_,reject) => {
                timer=setTimeout(() => reject(failure),milliseconds);
            })]);
        } finally { clearTimeout(timer); }
    }
    const bindingTimeout = new Error("Binding deadline");
    function bindingBudget() {
        // The entire attempt, including native identity and all tab reads,
        // must finish before the popup's existing ten-second observation limit.
        const deadline = performance.now() + 8000;
        function remaining() {
            const milliseconds = deadline - performance.now();
            if (!Number.isFinite(milliseconds) || milliseconds <= 0) throw bindingTimeout;
            return Math.ceil(milliseconds);
        }
        async function read(action) {
            const milliseconds = remaining();
            const value = await bounded(Promise.resolve().then(() => {
                remaining();
                return action();
            }),milliseconds,bindingTimeout);
            remaining();
            return value;
        }
        return {read,check:remaining};
    }
    const validTab = tab => !!tab && Number.isSafeInteger(tab.id) && tab.id >= 0 &&
        Number.isSafeInteger(tab.windowId) && tab.windowId >= 0 && XYZLCULab.labURL(tab.url);
    async function status() {
        let records = null;
        try { records = await journal.read(); } catch (_) {}
        return {receipt:latest,target:Array.from(bound.values())[0] || null,
            nativeConnected:port !== null,transportProbe:probeReceipt,contextId,
            receiptMirror:latestMirror ? {...latestMirror} : null,
            activeRequest:activeRequest ? {...activeRequest} : null,
            journal:records === null ? {state:"UNAVAILABLE",records:[]} : {
                state:"AVAILABLE",records:records.map(row => row.phase === "prepared" &&
                    activeRequest?.requestId !== row.requestId ? {...row,phase:"outcome-uncertain"} : row)
            }};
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
            return {code:"NATIVE_IDENTITY_MATCH",browserManifestVersion:version,nativeVersion:expectedNative,
                receiptMirrorConfigured:receipt.receiptMirrorConfigured === true};
        } catch (_) {
            return {code:"NATIVE_IDENTITY_UNAVAILABLE",browserManifestVersion:version};
        } finally { clearTimeout(timer); }
    }
    // Export only a committed journal row, never a request, target, or
    // authority. The native mirror is optional and independent of DOM evidence.
    async function publishCommittedReceipt(row) {
        const fields = ["schema","contextId","requestId","operation","startedAt","completedAt","receipt"];
        const result = (code,stored=false) => ({code,requestId:row.requestId,contextId:row.contextId,stored});
        if (Object.keys(row).length !== fields.length || !fields.every(k => Object.hasOwn(row,k)) ||
            row.schema !== 1 || !uuid(row.contextId) || !uuid(row.requestId) ||
            !Number.isSafeInteger(row.startedAt) || row.startedAt < 0 ||
            !Number.isSafeInteger(row.completedAt) || row.completedAt < 0 ||
            !XYZLCULab.validReceipt(row.operation,row.requestId,row.receipt))
            return result("MIRROR_RECORD_INVALID");
        const record = {schema:1,contextId:row.contextId,requestId:row.requestId,operation:row.operation,
            startedAt:row.startedAt,completedAt:row.completedAt,
            receipt:XYZLCULab.result({requestId:row.requestId},row.receipt.code,row.receipt.verified,
                row.receipt.changed,row.receipt.dispatched)};
        const manifestVersion = browser.runtime.getManifest().version;
        try {
            const reply = await bounded(browser.runtime.sendNativeMessage(nativeID,
                {kind:"lab-receipt-publish",version:1,manifestVersion,record}),2000);
            const keys = ["code","version","requestId","contextId","stored","verified"];
            const success = ["MIRROR_STORED","MIRROR_ALREADY_STORED"].includes(reply?.code);
            const denial = ["MIRROR_DISABLED","MIRROR_UNAVAILABLE","MIRROR_CONFLICT"].includes(reply?.code);
            if (!reply || typeof reply !== "object" || Array.isArray(reply) ||
                Object.keys(reply).length !== keys.length || !keys.every(k => Object.hasOwn(reply,k)) ||
                reply.version !== 1 || reply.requestId !== row.requestId || reply.contextId !== row.contextId ||
                reply.verified !== false || !(success || denial) || reply.stored !== success)
                return result("MIRROR_ACK_INVALID",null);
            return {...result(reply.code),stored:success};
        } catch (_) {
            // A timeout may follow actual storage. No publication retry and
            // no reinterpretation of a committed browser receipt.
            return result("MIRROR_ACK_UNAVAILABLE",null);
        }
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
                    port = null; bound.clear(); probeReceipt = null; mirrorConfigured = false; routeEpoch++;
                }
            });
            connected.onMessage.addListener(message => {
                if (port === connected) return receiveNative(message, connected);
            });
            return true;
        } catch (_) {
            port = null; bound.clear(); probeReceipt = null; mirrorConfigured = false; routeEpoch++;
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
            if (message.kind === "lab-status") return await status();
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
                // Remove local authority synchronously. A late or failed
                // document acknowledgement never restores that authority.
                bound.clear(); mirrorConfigured = false; routeEpoch++;
                bindingBusy = true;
                try {
                    if (old.length === 0)
                        return {revoked:true,documentRevocation:"NO_BOUND_DOCUMENT"};
                    let confirmed = true;
                    for (const target of old) {
                        try {
                            const receipt = await bounded(browser.tabs.sendMessage(target.tabId,
                                {kind:"lab-revoke",target},{frameId:0}),3000);
                            if (receipt?.revoked !== true) confirmed = false;
                        } catch (_) { confirmed = false; }
                    }
                    return {revoked:true,documentRevocation:confirmed?"CONFIRMED":"UNCONFIRMED"};
                } finally { bindingBusy = false; }
            }
            if (message.kind !== "lab-bind") return {code:"INVALID_POPUP_REQUEST"};
            if (busy || bindingBusy || bound.size !== 0) return {code:"REVOKE_EXISTING_BINDING_FIRST"};
            bindingBusy = true;
            const budget = bindingBudget();
            const epoch = routeEpoch;
            try {
                const tabs = await budget.read(() => browser.tabs.query({active:true,currentWindow:true}));
                if (!Array.isArray(tabs) || tabs.length !== 1 || !validTab(tabs[0]))
                    return {code:"NOT_A_LAB_TAB"};
                const tab = tabs[0];
                const matches = candidate => validTab(candidate) && candidate.id === tab.id &&
                    candidate.windowId === tab.windowId && candidate.url === tab.url;
                const selectedMatches = list => Array.isArray(list) && list.length === 1 && matches(list[0]);
                if (routeEpoch !== epoch) return {code:"TARGET_CHANGED"};
                const nativeIdentity = await budget.read(() => identifyNative());
                if (nativeIdentity.code !== "NATIVE_IDENTITY_MATCH") return nativeIdentity;
                const live = await budget.read(() => browser.tabs.get(tab.id));
                const current = await budget.read(() => browser.tabs.query({active:true,currentWindow:true}));
                if (routeEpoch !== epoch || !matches(live) || !selectedMatches(current))
                    return {code:"TARGET_CHANGED"};
                const target = await budget.read(() => browser.tabs.sendMessage(tab.id,
                    {kind:"lab-bind",tabId:tab.id,windowId:tab.windowId},{frameId:0}));
                if (routeEpoch !== epoch || !XYZLCULab.validTarget(target) ||
                    target.url !== tab.url || target.tabId !== tab.id || target.windowId !== tab.windowId)
                    return {code:"BINDING_REFUSED"};
                const confirmed = await budget.read(() => browser.tabs.get(tab.id));
                const selected = await budget.read(() => browser.tabs.query({active:true,currentWindow:true}));
                if (routeEpoch !== epoch || !matches(confirmed) || !selectedMatches(selected))
                    return {code:"TARGET_CHANGED"};
                budget.check();
                if (!ensurePort()) return {code:"NATIVE_PORT_UNAVAILABLE"};
                budget.check();
                if (routeEpoch !== epoch || !port) return {code:"TARGET_CHANGED"};
                // Only this still-current explicit attempt can publish a
                // route. Late content replies cannot execute this continuation.
                const admitted = Object.freeze({...target});
                bound.set(tab.id,admitted);
                mirrorConfigured = nativeIdentity.receiptMirrorConfigured === true;
                latest = null;
                latestMirror = null;
                return {target:admitted,nativeConnected:true,nativeIdentity};
            } catch (error) {
                return {code:error === bindingTimeout?"BINDING_TIMEOUT":"BINDING_UNAVAILABLE"};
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
        let prepared = false;
        let terminal = null;
        let target = null;
        // A captured opt-in only permits publication of this operation's
        // committed metadata, not restoration of a lost route or port.
        const publishToMirror = mirrorConfigured;
        activeRequest = {requestId:request.requestId,operation:request.operation,phase:"checking"};
        latest = null;
        latestMirror = null;
        const outcome = (code,dispatched=false) => XYZLCULab.result(request,code,false,false,dispatched);
        const sameTarget = live => target !== null && sourcePort === port &&
            bound.get(target.tabId) === target && live.id === target.tabId &&
            live.url === target.url && live.windowId === target.windowId;
        try {
            target = bound.get(request.target.tabId) || null;
            if (!target || !Object.keys(target).every(k => target[k] === request.target[k])) {
                terminal = outcome("TARGET_NOT_AUTHORIZED"); return;
            }
            const live = await bounded(browser.tabs.get(target.tabId),5000);
            if (!sameTarget(live)) {
                if (bound.get(target.tabId) === target) bound.delete(target.tabId);
                terminal = outcome("TARGET_CHANGED"); return;
            }
            let admission;
            try { admission = await journal.begin(request); }
            catch (_) { terminal = outcome("RECEIPT_JOURNAL_UNAVAILABLE"); return; }
            if (admission !== "PREPARED") {
                terminal = outcome(admission); return;
            }
            prepared = true;
            activeRequest.phase = "prepared";
            // A journal commit is not authority. Revalidate after that async
            // boundary, including a fresh tab sample, before the sole dispatch.
            const confirmed = await bounded(browser.tabs.get(target.tabId),5000);
            if (!sameTarget(confirmed)) {
                if (bound.get(target.tabId) === target) bound.delete(target.tabId);
                terminal = outcome("TARGET_CHANGED"); return;
            }
            const kind = request.operation === "verifyText" ? "lab-verify" : "lab-replace";
            dispatchAttempted = request.operation === "replaceText";
            activeRequest.phase = "dispatching";
            const receipt = await bounded(browser.tabs.sendMessage(target.tabId,{kind,request},{frameId:0}),15000);
            if (sourcePort === port && bound.get(target.tabId) === target &&
                XYZLCULab.validReceipt(request.operation,request.requestId,receipt)) {
                terminal = receipt.code === "OUTCOME_UNCERTAIN" ? outcome("OUTCOME_UNCERTAIN",dispatchAttempted) :
                    XYZLCULab.result(request,receipt.code,receipt.verified,receipt.changed,receipt.dispatched);
            } else {
                terminal = outcome("OUTCOME_UNCERTAIN",dispatchAttempted);
            }
        } catch (_) {
            terminal = outcome("OUTCOME_UNCERTAIN",dispatchAttempted);
        } finally {
            // An uncertain attempted mutation is not cancelled by a timeout
            // or by dropping the route. Never retry or restore its authority.
            if (terminal?.code === "OUTCOME_UNCERTAIN" && dispatchAttempted &&
                target && bound.get(target.tabId) === target) {
                bound.delete(target.tabId); routeEpoch++;
            }
            let committed = null;
            if (prepared) {
                activeRequest.phase = "recording";
                try { committed = await journal.complete(request,terminal); }
                catch (_) {
                    terminal = outcome("OUTCOME_UNCERTAIN",dispatchAttempted);
                    if (target && bound.get(target.tabId) === target) {
                        bound.delete(target.tabId); routeEpoch++;
                    }
                }
            }
            if (committed && publishToMirror) {
                activeRequest.phase = "mirroring";
                // Failure here must not alter the already committed receipt.
                // No mirror attempt can dispatch a page operation.
                try { latestMirror = await publishCommittedReceipt(committed); }
                catch (_) {
                    latestMirror = {code:"MIRROR_ACK_UNAVAILABLE",requestId:request.requestId,contextId,stored:null};
                }
            }
            latest = terminal;
            activeRequest = null;
            busy = false;
        }
    }
})();
