"use strict";
// Shared by the isolated content script, background and owned lab fixture.
// No remote code, arbitrary selectors, credentials, file input, click or submit.
globalThis.XYZLCULab = (() => {
    const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
    const FIELD = /^[A-Za-z][A-Za-z0-9_-]{0,63}$/;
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
    const text = v => typeof v === "string" && v.length <= 4000 &&
        !v.includes("\u0000");
    function validRequest(r) {
        return keys(r, ["version", "requestId", "operation", "target", "fieldId", "expected", "value"]) &&
            r.version === 1 && typeof r.requestId === "string" && UUID.test(r.requestId) &&
            r.operation === "replaceText" && keys(r.target, ["tabId", "windowId", "url", "documentToken"]) &&
            Number.isSafeInteger(r.target.tabId) && r.target.tabId >= 0 &&
            Number.isSafeInteger(r.target.windowId) && r.target.windowId >= 0 &&
            labURL(r.target.url) && typeof r.target.documentToken === "string" && UUID.test(r.target.documentToken) &&
            typeof r.fieldId === "string" && FIELD.test(r.fieldId) &&
            text(r.expected) && text(r.value);
    }
    const result = (r, code, verified = false, changed = false, dispatched = false) =>
        ({ version: 1, requestId: r && typeof r.requestId === "string" && UUID.test(r.requestId) ? r.requestId : null,
            code, verified, changed, dispatched });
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
        async function replace(r) {
            if (!validRequest(r)) return result(r, "INVALID_REQUEST");
            if (!binding || !pageAllowed() || now() >= binding.expires ||
                location.href !== binding.url ||
                !["tabId", "windowId", "url", "documentToken"].every(k => binding[k] === r.target[k])) {
                return result(r, "TARGET_NOT_AUTHORIZED");
            }
            if (seen.has(r.requestId)) return result(r, "REPLAY_REFUSED");
            if (seen.size >= 128) return result(r, "SESSION_CAPACITY");
            seen.add(r.requestId); // Record intent, including refusal. Never replay a mutation.
            // An ID is deliberately not a general selector. Prove uniqueness.
            const matches = document.querySelectorAll("[id]");
            if (matches.length > 2048) return result(r, "DOM_BUDGET");
            const nodes = Array.from(matches).filter(e => e.id === r.fieldId);
            if (nodes.length !== 1) return result(r, "FIELD_NOT_UNIQUE");
            const el = nodes[0];
            const w = document.defaultView;
            if (!w || !el.isConnected || el.ownerDocument !== document ||
                !(el instanceof w.HTMLTextAreaElement || (el instanceof w.HTMLInputElement && el.type === "text")) ||
                el.disabled || el.readOnly || el.matches(":disabled") ||
                el.closest('[hidden],[inert],[aria-hidden="true"]') ||
                el.getClientRects().length === 0) return result(r, "FIELD_NOT_EDITABLE");
            if (el.value !== r.expected) return result(r, "STALE_VALUE");
            if (r.expected === r.value) return result(r, "UNCHANGED", true);
            const proto = el instanceof w.HTMLTextAreaElement ? w.HTMLTextAreaElement.prototype : w.HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, "value")?.set;
            if (!setter) return result(r, "SETTER_UNAVAILABLE");
            // Browser extension is explicitly authorized to edit this lab page.
            // These are ordinary DOM notifications, not trusted user input.
            try {
                setter.call(el, r.value);
                el.dispatchEvent(new w.Event("input", {bubbles: true}));
                el.dispatchEvent(new w.Event("change", {bubbles: true}));
                await new Promise(resolve => w.setTimeout(resolve, 0));
                if (!binding || location.href !== r.target.url || now() >= binding.expires ||
                    binding.documentToken !== r.target.documentToken || !el.isConnected ||
                    document.getElementById(r.fieldId) !== el || el.value !== r.value) {
                    return result(r, "OUTCOME_UNCERTAIN", false, false, true);
                }
                return result(r, "VERIFIED_DOM_VALUE", true, true, true);
            } catch (_) { return result(r, "OUTCOME_UNCERTAIN", false, false, true); }
        }
        return Object.freeze({bind, revoke, replace});
    }
    return Object.freeze({labURL, validRequest, createSession, result});
})();
