"use strict";
(() => {
    const actions = [["bind","lab-bind"],["revoke","lab-revoke"],["status","lab-status"],["identify","lab-identify"],["connect","lab-connect-diagnostic"]];
    const byId = id => document.getElementById(id);
    const out = byId("result");
    const notice = byId("notice");
    const response = byId("result-kind");
    const group = byId("actions");
    let busy = false;
    const state = (id,text,tone="") => {
        const el = byId(id);
        el.textContent = text;
        el.dataset.tone = tone;
    };
    const unknown = () => {
        state("connection","Not checked");
        state("document-state","Not checked");
        state("receipt-state","Not checked");
    };
    const codeOf = value => typeof value?.code === "string" ? value.code : null;
    function summarize(value) {
        unknown();
        const code = codeOf(value);
        const receipt = value?.receipt;
        if (typeof value?.nativeConnected === "boolean")
            state("connection",value.nativeConnected ? "Port object reported" : "Not connected",value.nativeConnected ? "" : "warn");
        if (Object.hasOwn(value ?? {},"target"))
            state("document-state",value.target ? "Binding recorded" : "No binding reported",value.target ? "" : "warn");
        if (Object.hasOwn(value ?? {},"receipt")) {
            if (receipt?.code === "VERIFIED_DOM_VALUE" && receipt.verified === true)
                state("receipt-state","DOM equality reported","ok");
            else state("receipt-state",codeOf(receipt) ?? "No receipt reported",receipt ? "warn" : "");
        }
        // A historical receipt never means the original port or document
        // binding is still alive. Show in-flight and recovered metadata separately.
        if (value?.activeRequest) {
            state("receipt-state","Operation in progress — inspect UUID");
        } else if (value?.journal?.state === "UNAVAILABLE") {
            state("receipt-state","Receipt journal unavailable","warn");
        } else if (!receipt && value?.journal?.state === "AVAILABLE") {
            const records = value.journal.records;
            const last = Array.isArray(records) ? records.at(-1) : null;
            if (last?.phase === "outcome-uncertain")
                state("receipt-state","Previous outcome uncertain","warn");
            else if (last?.phase === "completed")
                state("receipt-state","Historical receipt — inspect UUID");
        }
        if (value?.transportProbe?.code === "NATIVE_PORT_PROBE_RECEIVED")
            state("connection","Probe received — match UUID");
        if (code === "PORT_OBJECT_CREATED")
            state("connection","Port object reported");
        if (value?.revoked === true)
            state("document-state","Revocation reported");
        const identity = value?.nativeIdentity ?? value;
        const identityOK = identity?.code === "NATIVE_IDENTITY_MATCH";
        if (identityOK) byId("version").textContent = identity.browserManifestVersion ?? "Lab";
        response.textContent = code ?? (value?.revoked === true ? "Revocation" : value?.target ? "Binding / status" : "Status");
        if (value?.target && identityOK)
            notice.textContent = "Binding recorded in this response. Check the exact target and expiry before dispatch.";
        else if (code === "PORT_OBJECT_CREATED")
            notice.textContent = "Port object created. A matching native probe UUID is still required.";
        else if (code === "NATIVE_IDENTITY_MATCH")
            notice.textContent = "Native version challenge matched. This is not webpage authorization.";
        else if (value?.revoked === true)
            notice.textContent = value.documentRevocation === "UNCONFIRMED" ?
                "Local binding removed; document revocation unconfirmed. Do not reuse the previous binding." :
                "Revocation returned. Do not reuse the previous binding.";
        else if (value?.activeRequest || value?.journal)
            notice.textContent = "Inspect the exact UUID and independent page evidence. Stored receipts never restore a binding or permit replay.";
        else if (Object.hasOwn(value ?? {},"receipt"))
            notice.textContent = "Status is a point-in-time observation. Compare the exact UUID and independent page evidence.";
        else
            notice.textContent = "Inspect the exact response before another action. No operation is retried automatically.";
    }
    try {
        const version = browser.runtime.getManifest().version;
        if (typeof version === "string") byId("version").textContent = version;
    } catch (_) {}
    for (const [id,kind] of actions) {
        byId(id).addEventListener("click",async () => {
            if (busy) return;
            busy = true;
            group.setAttribute("aria-busy","true");
            for (const [button] of actions) byId(button).disabled = true;
            unknown();
            out.textContent = "";
            response.textContent = "Reading…";
            notice.textContent = "Waiting for the requested operation. Do not repeat an uncertain action.";
            let timer;
            try {
                const value = await Promise.race([
                    browser.runtime.sendMessage({kind}),
                    new Promise((_,reject) => { timer=setTimeout(() => reject(new Error("timeout")),10000); })
                ]);
                if (!value || typeof value !== "object") throw new Error("invalid response");
                // Keep the full exact response readable and selectable. Never
                // substitute a visual summary for the existing JSON contract.
                out.textContent = JSON.stringify(value,null,2);
                summarize(value);
            } catch (_) {
                unknown();
                response.textContent = "Unavailable";
                notice.textContent = "Outcome unavailable. Inspect status before another action; no automatic retry.";
                out.textContent = "Operation unavailable. Inspect before retrying.";
            } finally {
                clearTimeout(timer);
                busy = false;
                group.setAttribute("aria-busy","false");
                for (const [button] of actions) byId(button).disabled = false;
            }
        });
    }
})();
