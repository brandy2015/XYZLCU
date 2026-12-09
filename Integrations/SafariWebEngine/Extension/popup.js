"use strict";
for (const [id,kind] of [["bind","lab-bind"],["revoke","lab-revoke"],["status","lab-status"],["identify","lab-identify"],["connect","lab-connect-diagnostic"]]) {
    document.getElementById(id).addEventListener("click",async () => {
        const out = document.getElementById("result");
        try { out.textContent = JSON.stringify(await browser.runtime.sendMessage({kind}),null,2); }
        catch (_) { out.textContent = "Operation unavailable. Inspect before retrying."; }
    });
}
