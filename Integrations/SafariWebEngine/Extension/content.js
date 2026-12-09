"use strict";
(() => {
    if (window !== window.top || !XYZLCULab.labURL(location.href)) return;
    const session = XYZLCULab.createSession(document, location);
    addEventListener("pagehide", () => session.revoke());
    browser.runtime.onMessage.addListener((message, sender, reply) => {
        if (sender.id !== browser.runtime.id || !message || typeof message !== "object") return false;
        if (message.kind === "lab-bind") {
            reply(session.bind(message.tabId, message.windowId)); return false;
        }
        if (message.kind === "lab-revoke") {
            reply({revoked:session.revokeTarget(message.target)}); return false;
        }
        if (message.kind === "lab-verify") {
            try { reply(session.verify(message.request)); }
            catch (_) { reply(XYZLCULab.result(message.request, "VERIFICATION_UNAVAILABLE")); }
            return false;
        }
        if (message.kind !== "lab-replace") return false;
        session.replace(message.request).then(reply, () => reply(XYZLCULab.result(message.request, "OUTCOME_UNCERTAIN")));
        return true;
    });
})();
