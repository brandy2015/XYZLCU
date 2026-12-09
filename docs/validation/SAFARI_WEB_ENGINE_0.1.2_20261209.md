# Safari Web Engine Lab 0.1.2 — registration diagnostics

2026-12-09, M6-1, macOS 27.2.1, Xcode 27.2.

The browser remains restricted to the authorized synthetic loopback fixture. This is not production Safari support or a fix for AX textarea writes. CLI 0.14.2-rc.5 is unchanged.

## Observations and changes

- Before the change, PluginKit listed two development bundles with the same extension identifier and native marketing version 1.0/build 1, despite manifests 0.1.0 and 0.1.1. The newer path was preferred; Safari settings still displayed the old 0.1.0 detail and two enabled rows.
- Two guarded attempts to remove the old registration stopped before dispatch because official state could not be established reliably. No registration removal or permission election was performed.
- Added native bundle version derivation/verification from the manifest and error-domain/code diagnostics to the read-only host status. The native major component is offset by one to preserve the old template's native numbering floor; manifest 0.1.2 maps to native 1.1.2 for marketing and build. The status receipt includes actual host marketing/build versions. Unknown state is not false or enabled.
- Rebuilt the signed development bundle at the existing 0.1.1 build path with the existing Apple Development team. Archived the previous package and tested the ZIP; SHA-256 3a8ded4a80550bf822133aa4773dec38338695369c08ec27f40ee403cd8dabbe. No third path was intentionally registered; website permissions were not expanded.
- Actual Xcode build succeeded. Both host and extension versions and identifiers, packaged manifest, deep strict signature, sandbox and loopback-only scope verified. Preferred PluginKit entry is now 1.1.2; the older 1.0 registration remains.
- Six separate official Safari state observations: three succeeded with enabled=true, three returned stateReadback=false, enabled=null, SFErrorDomain code 1. The installed macOS SDK defines SFErrorNoExtensionFound = 1. Apple describes this as the extension not found or not owned by the caller. These observations do not prove the cause of the intermittent error or that a version change alone resolves it.
- Hidden real WebKit acceptance 27/27, mocked browser routing 16/16. No live Safari document was bound and no production page or review metadata was modified.

## Remaining gate

A single unambiguous development extension registration and stable official state are needed, followed by explicit user binding of the owned loopback fixture, one native dispatch, a distinct verification request and independent DOM readback. Do not automatically grant permission, force extension elections, switch an uncertain operation to a different route or infer success from a delivery callback.

Apple reference: https://developer.apple.com/documentation/safariservices/sferror/code/noextensionfound
