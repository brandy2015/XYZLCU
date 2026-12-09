"use strict";
// Extension-origin metadata only. No document token, URL, selector, old/new
// text, queued request or authority is stored. IndexedDB is an experimental
// persistence backend; failure must not authorize a page dispatch.
globalThis.XYZLCUReceiptJournal = (() => {
    const limit = 32;
    const uuid = v => typeof v === "string" &&
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
    const time = v => Number.isSafeInteger(v) && v >= 0;
    const exactKeys = (o, names) => o && typeof o === "object" && !Array.isArray(o) &&
        Object.keys(o).length === names.length && names.every(k => Object.hasOwn(o,k));
    const valid = row => exactKeys(row, ["schema","contextId","requestId","operation","startedAt","completedAt","receipt"]) &&
        row.schema === 1 && uuid(row.contextId) && uuid(row.requestId) &&
        ["replaceText","verifyText"].includes(row.operation) && time(row.startedAt) &&
        ((row.completedAt === null && row.receipt === null) ||
         (time(row.completedAt) && XYZLCULab.validReceipt(row.operation,row.requestId,row.receipt)));
    function checked(rows) {
        if (!Array.isArray(rows) || rows.length > limit || !rows.every(valid) ||
            new Set(rows.map(row => row.requestId)).size !== rows.length)
            throw new Error("Invalid receipt journal");
        return rows.slice().sort((a,b) => a.startedAt-b.startedAt || a.requestId.localeCompare(b.requestId));
    }

    // Resolve only after transaction completion, never after a put request's
    // success. Late opens/transactions cannot grant permission to dispatch.
    function transact(mode, edit) {
        return new Promise((resolve,reject) => {
            let done = false, db = null, tx = null, output;
            const finish = (error, value) => {
                if (done) return;
                done = true; clearTimeout(timer);
                if (error && tx) { try { tx.abort(); } catch (_) {} }
                if (db) db.close();
                error ? reject(error) : resolve(value);
            };
            const fail = () => finish(new Error("Receipt journal unavailable"));
            const timer = setTimeout(fail,3000);
            try {
                const request = indexedDB.open("xyzlcu-lab-receipts-v1",1);
                request.onblocked = fail;
                request.onerror = fail;
                request.onupgradeneeded = event => {
                    if (done || event.oldVersion !== 0) { request.transaction.abort(); return; }
                    request.result.createObjectStore("receipts",{keyPath:"requestId"});
                };
                request.onsuccess = () => {
                    if (done) { request.result.close(); return; }
                    db = request.result;
                    try {
                        tx = db.transaction("receipts",mode);
                        tx.onabort = fail;
                        tx.onerror = fail;
                        tx.oncomplete = () => finish(null,output);
                        const store = tx.objectStore("receipts");
                        const read = store.getAll(undefined,limit+1);
                        read.onerror = fail;
                        read.onsuccess = () => {
                            if (done) return;
                            try {
                                const plan = edit(read.result);
                                output = plan.value;
                                if (plan.remove !== undefined) store.delete(plan.remove);
                                if (plan.put !== undefined) store.put(plan.put);
                            } catch (_) { fail(); }
                        };
                    } catch (_) { fail(); }
                };
            } catch (_) { fail(); }
        });
    }

    function create(contextId, transaction = transact, now = () => Date.now()) {
        if (!uuid(contextId)) throw new Error("Invalid journal context");
        function begin(request) {
            if (!XYZLCULab.validRequest(request)) return Promise.reject(new Error("Invalid journal request"));
            const {requestId, operation} = request;
            return transaction("readwrite", rows => {
                rows = checked(rows);
                if (rows.some(row => row.requestId === requestId)) return {value:"REPLAY_REFUSED"};
                const oldestCompleted = rows.find(row => row.receipt !== null);
                if (rows.length === limit && !oldestCompleted) return {value:"JOURNAL_CAPACITY"};
                const row = {schema:1,contextId,requestId,operation,startedAt:now(),completedAt:null,receipt:null};
                if (!valid(row)) throw new Error("Invalid journal metadata");
                return {value:"PREPARED",put:row,
                    ...(rows.length === limit ? {remove:oldestCompleted.requestId} : {})};
            });
        }
        function complete(request, receipt) {
            if (!XYZLCULab.validReceipt(request.operation,request.requestId,receipt))
                return Promise.reject(new Error("Invalid completion receipt"));
            // Construct a new object; never retain a provider response or request.
            const {requestId, operation} = request;
            const safeReceipt = XYZLCULab.result({requestId},receipt.code,receipt.verified,receipt.changed,receipt.dispatched);
            return transaction("readwrite", rows => {
                rows = checked(rows);
                const old = rows.find(row => row.requestId === requestId);
                if (!old || old.contextId !== contextId || old.operation !== operation || old.receipt !== null)
                    throw new Error("Receipt transition refused");
                const row = {...old,completedAt:now(),receipt:safeReceipt};
                if (!valid(row)) throw new Error("Invalid terminal metadata");
                return {value:safeReceipt,put:row};
            });
        }
        function read() {
            return transaction("readonly", rows => ({value:checked(rows).map(row => ({
                ...row,historical:row.contextId !== contextId,
                phase:row.receipt !== null ? "completed" :
                    row.contextId === contextId ? "prepared" : "outcome-uncertain"
            }))}));
        }
        return Object.freeze({begin,complete,read});
    }
    return Object.freeze({create});
})();
