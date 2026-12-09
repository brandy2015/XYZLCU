"use strict";
// Shared by the isolated content script, background and owned lab fixture.
// No remote code, arbitrary selectors, credentials, file input, click or submit.
globalThis.XYZLCULab = (() => {
    const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$(?![\s\S])/i;
    const FIELD = /^[A-Za-z][A-Za-z0-9_-]{0,63}$(?![\s\S])/;
    const keys = (o, names) => o !== null && typeof o === "object" &&
        !Array.isArray(o) && Object.keys(o).length === names.length &&
        names.every(k => Object.prototype.hasOwnProperty.call(o, k));
    const labURL = value => {
        if (typeof value !== "string" || value.length > 512) return false;
        try {
            const u = new URL(value);
            return u.protocol === "http:" && u.hostname === "127.0.0.1" &&
                Number(u.port) >= 1024 && Number(u.port) <= 65535 &&
                !u.username && !u.password && !u.search && !u.hash &&
                /^\/xyzlcu-lab\/[a-f0-9]{32}\/index\.html$/.test(u.pathname) &&
                u.href === value;
        } catch (_) { return false; }
    };
    function text(v) {
        if (typeof v !== "string" || v.length > 4000 || v.includes("\u0000")) return false;
        // Both native Foundation and JavaScript must agree on valid Unicode.
        for (let i = 0; i < v.length; i++) {
            const unit = v.charCodeAt(i);
            if (unit >= 0xD800 && unit <= 0xDBFF) {
                if (++i >= v.length) return false;
                const low = v.charCodeAt(i);
                if (low < 0xDC00 || low > 0xDFFF) return false;
            } else if (unit >= 0xDC00 && unit <= 0xDFFF) return false;
        }
        return true;
    }
    function validTarget(target) {
        return keys(target, ["tabId", "windowId", "url", "documentToken"]) &&
            Number.isSafeInteger(target.tabId) && target.tabId >= 0 &&
            Number.isSafeInteger(target.windowId) && target.windowId >= 0 &&
            labURL(target.url) && typeof target.documentToken === "string" && UUID.test(target.documentToken);
    }
    function validRequest(r) {
        if (!r || typeof r !== "object") return false;
        const fields = ["version", "requestId", "operation", "target", "fieldId", "expected"];
        if (r.operation === "replaceText") fields.push("value");
        else if (r.operation !== "verifyText") return false;
        return keys(r, fields) &&
            r.version === 1 && typeof r.requestId === "string" && UUID.test(r.requestId) &&
            validTarget(r.target) &&
            typeof r.fieldId === "string" && FIELD.test(r.fieldId) &&
            text(r.expected) && (r.operation !== "replaceText" || text(r.value));
    }
    const result = (r, code, verified = false, changed = false, dispatched = false) =>
        ({ version: 1, requestId: r && typeof r.requestId === "string" && UUID.test(r.requestId) ? r.requestId : null,
            code, verified, changed, dispatched });
    // The browser transport must not treat a matching UUID alone as proof.
    // Only known, internally consistent receipts without extra data are accepted.
    const denialCodes = new Set([
        "INVALID_REQUEST", "TARGET_NOT_AUTHORIZED", "REPLAY_REFUSED", "SESSION_CAPACITY",
        "DOM_BUDGET", "FIELD_NOT_UNIQUE", "FIELD_NOT_EDITABLE", "STALE_VALUE",
        "TEXT_NOT_REPRESENTABLE", "SETTER_UNAVAILABLE", "VALUE_MISMATCH",
        "VERIFICATION_UNAVAILABLE", "TARGET_CHANGED"
    ]);
    function validReceipt(operation, requestId, receipt) {
        if (!["replaceText", "verifyText"].includes(operation) ||
            typeof requestId !== "string" || !UUID.test(requestId) ||
            !keys(receipt, ["version", "requestId", "code", "verified", "changed", "dispatched"]) ||
            receipt.version !== 1 || receipt.requestId !== requestId ||
            typeof receipt.verified !== "boolean" || typeof receipt.changed !== "boolean" ||
            typeof receipt.dispatched !== "boolean") return false;
        if (receipt.code === "VERIFIED_DOM_VALUE") {
            return receipt.verified &&
                receipt.changed === (operation === "replaceText") &&
                receipt.dispatched === (operation === "replaceText");
        }
        if (receipt.code === "UNCHANGED")
            return operation === "replaceText" && receipt.verified && !receipt.changed && !receipt.dispatched;
        if (receipt.code === "OUTCOME_UNCERTAIN")
            return !receipt.verified && !receipt.changed && (operation === "replaceText" || !receipt.dispatched);
        return denialCodes.has(receipt.code) && !receipt.verified && !receipt.changed && !receipt.dispatched;
    }
    function createSession(document, location, now = () => Date.now(), newToken = () => crypto.randomUUID()) {
        let binding = null;
        const seen = new Set();
        const pageAllowed = () => labURL(location.href) &&
            document.querySelector('meta[name="xyzlcu-owned-lab"][content="v1"]') !== null;
        function bind(tabId, windowId) {
            if (!pageAllowed() || !Number.isSafeInteger(tabId) || tabId < 0 ||
                !Number.isSafeInteger(windowId) || windowId < 0) return null;
            binding = { tabId, windowId, url: location.href, documentToken: newToken(), expires: now() + 300000 };
            seen.clear();
            const {expires, ...target} = binding;
            return target;
        }
        function revoke() { binding = null; seen.clear(); }
        function revokeTarget(target) {
            if (!binding || !validTarget(target) ||
                !Object.keys(target).every(k => binding[k] === target[k])) return false;
            revoke();
            return true;
        }
        const boundTo = r => !!binding && pageAllowed() && now() < binding.expires &&
            location.href === binding.url &&
            ["tabId", "windowId", "url", "documentToken"].every(k => binding[k] === r.target[k]);
        function admit(r) {
            if (!validRequest(r)) return "INVALID_REQUEST";
            if (!boundTo(r)) return "TARGET_NOT_AUTHORIZED";
            if (seen.has(r.requestId)) return "REPLAY_REFUSED";
            if (seen.size >= 128) return "SESSION_CAPACITY";
            seen.add(r.requestId); // Read and write requests share the same bounded replay ledger.
            return null;
        }
        function field(r) {
            // An ID is deliberately not a general selector. Prove uniqueness.
            const matches = document.querySelectorAll("[id]");
            if (matches.length > 2048) return {code: "DOM_BUDGET"};
            const nodes = Array.from(matches).filter(e => e.id === r.fieldId);
            if (nodes.length !== 1) return {code: "FIELD_NOT_UNIQUE"};
            const el = nodes[0];
            const w = document.defaultView;
            if (!w || !el.isConnected || el.ownerDocument !== document ||
                !(el instanceof w.HTMLTextAreaElement || (el instanceof w.HTMLInputElement && el.type === "text")) ||
                el.disabled || el.readOnly || el.matches(":disabled") ||
                el.closest('[hidden],[inert],[aria-hidden="true"]') ||
                el.getClientRects().length === 0) return {code: "FIELD_NOT_EDITABLE"};
            return {el, w};
        }
        function verify(r) {
            if (!r || r.operation !== "verifyText") return result(r, "INVALID_REQUEST");
            const denial = admit(r);
            if (denial) return result(r, denial);
            const current = field(r);
            if (current.code) return result(r, current.code);
            // Return only comparison status, never the actual field content.
            return result(r, current.el.value === r.expected ? "VERIFIED_DOM_VALUE" : "VALUE_MISMATCH",
                current.el.value === r.expected);
        }
        async function replace(r) {
            if (!r || r.operation !== "replaceText") return result(r, "INVALID_REQUEST");
            const denial = admit(r);
            if (denial) return result(r, denial);
            const current = field(r);
            if (current.code) return result(r, current.code);
            const {el, w} = current;
            if (el.value !== r.expected) return result(r, "STALE_VALUE");
            // DOM text controls normalize line endings; single-line inputs
            // strip newlines. Refuse nonrepresentable exact writes before
            // dispatch, rather than mutate and report a misleading mismatch.
            if (r.value.includes("\r") ||
                (el instanceof w.HTMLInputElement && r.value.includes("\n"))) {
                return result(r, "TEXT_NOT_REPRESENTABLE");
            }
            if (r.expected === r.value) return result(r, "UNCHANGED", true);
            const proto = el instanceof w.HTMLTextAreaElement ? w.HTMLTextAreaElement.prototype : w.HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, "value")?.set;
            if (!setter) return result(r, "SETTER_UNAVAILABLE");
            // Browser extension is explicitly authorized to edit this lab page.
            // These are ordinary DOM notifications, not trusted user input.
            try {
                setter.call(el, r.value);
                el.dispatchEvent(new w.Event("input", {bubbles: true}));
                // The input handler can synchronously detach the node,
                // revoke the binding or roll back its value. Do not emit a
                // second event on a stale or no-longer-authorized field.
                const afterInput = field(r);
                if (!boundTo(r) || afterInput.code || afterInput.el !== el || el.value !== r.value) {
                    return result(r, "OUTCOME_UNCERTAIN", false, false, true);
                }
                el.dispatchEvent(new w.Event("change", {bubbles: true}));
                // Observe the original node at several points after the single dispatch.
                // This detects immediate and short delayed page-framework reversion, but
                // cannot establish remote server persistence or unlimited future stability.
                // A failed observation never causes another mutation.
                for (const delay of [0, 40, 120]) {
                    await new Promise(resolve => w.setTimeout(resolve, delay));
                    if (!boundTo(r) || !el.isConnected) {
                        return result(r, "OUTCOME_UNCERTAIN", false, false, true);
                    }
                    const observed = field(r);
                    if (observed.code || observed.el !== el || el.value !== r.value) {
                        return result(r, "OUTCOME_UNCERTAIN", false, false, true);
                    }
                }
                return result(r, "VERIFIED_DOM_VALUE", true, true, true);
            } catch (_) { return result(r, "OUTCOME_UNCERTAIN", false, false, true); }
        }
        return Object.freeze({bind, revoke, revokeTarget, replace, verify});
    }
    return Object.freeze({labURL, validTarget, validRequest, validReceipt, createSession, result});
})();
