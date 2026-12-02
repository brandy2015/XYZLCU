# XYZLCU 0.8.0 identity verification

> Historical test results for maintainers reviewing the 0.8.0 identity interface. The counts below apply to that release. For window control and permissions in 0.12.2, see the [user guide](USER_GUIDE.md) or the [中文操作指南](USER_GUIDE.zh-CN.md).

Phase L3, 2026-11-15. Implements a conservative, bounded portion of the revised [design](IDENTITY_PROOF_DESIGN.md) and [review](IDENTITY_PROOF_REVIEW.md). This report does **not** accept XYZStudio computer tools. All consumer operation admission remains unavailable.

## Implemented and deferred

| Area | Built behavior | Remaining gate |
| --- | --- | --- |
| Execution-time process identity | Native complete PROC_PIDTBSDINFO start seconds/microseconds, boot UUID, effective UID, canonical executable, device/inode/SHA-256, validated dynamic/static code, executing architecture and signature observations; fresh pre/post full comparison; expected-process FD check | Non-atomic multi-provider observation; no audit-token attestation or authenticated consumer admission |
| Structured protocol | Closed design schema, duplicate-key/UTF-8/depth/size rejection, semantic operation checks, canonical hashes, nonce/sequence/capacity ledger, payload withholding and stable failure envelope | No negotiated HMAC or authenticated consumer transport; integrity requests refuse |
| Window/AX proof coordinator | Injectable providers; two pre-observations and postcheck; window/element/context/signature/display mismatch and known generation replacement fail; unprovable required assurance refuses before primitive | No public generic window/control incarnation or reviewed AX mapping/surface provider; production reads/actions unavailable |
| Authority/publication | Independent revoke/dispatch mutex, local deadline transition, once-only pending-response ledger with full expected identity; tests of revoke/duplicate/capacity behavior | Helpers are not integrated into XYZStudio's authenticated live origin/lock/owner/TCC authority or all publication sinks; host acceptance remains separate |
| Protected apps | Conservative built-in seed denials, suspicious signer handling, exact/final-component-glob owner additions, strict schema, trusted account-home/no-follow FD traversal, mode/owner/link/size checks, exact overlay revision/digest continuity | Third-party publisher artifacts and family/helper/host attribution not reviewed; consumer Unknown unavailable. External trusted owner high-water/session admission not implemented |
| SCK | Compiled fresh unique CG+SC exact-window object service; owner/bundle/layer/frame checks, one-shot private image, child exclusion on 14.2+, pre/post guard, no desktop crop or CLI/cache fallback | No production admission/provider; no actual pixel capture or thumbnail positive acceptance. macOS 13/14.0 new capture refuses unsupported composition |
| Picker | Bounded metadata catalog, fresh discovery tokens, protected redaction, nonselectable candidates and explicit thumbnail reasons; no capture to classify a surface | No authenticated owner role/catalog binding, selectable target or image thumbnails |
| Safe launch | Validated bundle-ID CLI shape and unavailable response; compiled NSWorkspace no-args/no-URL/no-documents/no-activation/no-substitution/no-prompt dispatcher | Path/publisher allowlist, reviewed current OS launch trust, exact checked-code submission and complete callback proof unavailable; CLI performs zero AppKit launches |
| Compatibility | All legacy content/input/action/permission-request/activation/lock-create paths refuse before dispatch; aliases, batches and MCP covered; no display prewarm/live/diff producer admission | Intentional compatibility break; old scripts are not usable as computer-control tools |

No flag enables unavailable capabilities. An unsigned/ad-hoc fixture or matching endpoint descriptors cannot create a publisher grant or prove arbitrary-app continuity. Native service implementation is distinct from reachable CLI support.

## Verification environment and commands

The 0.8.0 release used the Xcode SDK to build universal arm64 and x86_64 binaries. Their ad-hoc signing identifiers were `com.xyztech.xyzlcu` (core) and `com.xyztech.xyzlcu.client` (client). Runtime testing covered Apple Silicon. Intel slices received build and signature checks. No runtime acceptance was recorded for macOS 13 or 14 capture.

The release team ran the following commands from the source checkout during the 0.8.0 verification. In a current checkout, these scripts use the current source and binaries. To choose an individual 0.12.2 background-window check, use the [current regression checklist](TODO.md).

```sh
./build.sh
swift test
./scripts/unit_test.sh
./scripts/selftest.sh
./scripts/identity_integration_test.sh
./scripts/bg_selftest.sh
./build.sh --install
xyzlcu --version
```

Aggregate counts follow. The test scripts write local reports under the ignored `build/` directory.

## Test interpretation

XCTest uses injectable process/signature/window/AX/policy/clock/primitive providers. It asserts zero dispatch for precheck refusals and absence of result/proof for postcheck failures. Coverage includes real isolated policy files (0600/0700, symlink, hardlink, FIFO, oversized file, missing overlay/continuity, non-directory FD and noncanonical revision), every builtin protected seed, PID reuse, executable/signature mismatch, cooperative window reuse, indistinguishable ABA refusal, AX element replacement/context, frame tolerance and cumulative drift, display scale, protected refusal, canonical nonce echo, replay/sequence/capacity, schema and Unicode distinctions, stale capture timestamps, cancellation, dispatch ordering and host duplicate-consumption races.

The integration suite builds an ad-hoc fixture bundle in a private temporary directory and a passive AppKit test host. It opens only this fixture with background NSWorkspace configuration, two nonce-bearing windows, and no input events. Private run-ID authenticated files ask the fixture itself to recreate a window/control and quit; this is fixture lifecycle coverage, not proof that XYZLCU performed AX actions or detected real OS ABA reuse. Native process checks target only that fixture, including a stale expected start and changed expected executable digest. An isolated owned daemon tests its actual executor PID, metadata, refusal on consumer admission, empty capture buffers and clean socket shutdown. The fixture monitors whether it ever became active at 50 ms intervals; frontmost/pointer snapshots and this monitor are observations, not continuous OS isolation proof.

Positive AX content/actions, window/control incarnation and SCK pixel/thumbnail checks are named SKIPs when the shipping provider cannot meet requirements. Missing TCC is separately detected and reported as SKIP, never requested. Launch integration uses the fixture host, not the unavailable production open-app route. The CLI route is checked for refusal and zero dispatch.

Existing permissions did not waive the missing identity and surface provider requirements. The run did not request new grants or send global input.

## TCC and installed executors

macOS attributes permissions to the actual executor and its responsible host. Switching the host or changing a signed binary can change the authorization decision. The release tests checked permissions passively.

MCP stdio servers already running from an old mapped executable cannot be replaced in place through their unrelated host's private pipes. Their hosts must reconnect/restart the MCP session to load 0.8.0. This does not require restarting or acting on the host application through UI automation. Socket `serve` daemons are independently inspected and cleanly restarted if present.

## XYZStudio contract

1. Query `capabilities --json`; `consumer_available:false` and empty `consumer_transports` are authoritative. Do not enable computer tools.
2. `identity-observe` and `identity-check` produce `kind:process-observation`, diagnostic metadata only, explicitly separate from `urn:xyzlcu:identity-proof:1` content Success. The FD request is closed `{schema_version:1,nonce,expected}`; expected is the complete prior `observed_pre` process object. Canonical nonce is 32 bytes unpadded base64url (43 characters). Successful checks compare the full frozen object twice and echo the nonce.
3. Full process start time preserves decimal-string seconds plus integer microseconds. Executor start time is an exact combined decimal microsecond string. Continuous nanosecond counters are decimal strings. Signing identifiers and bundle IDs are distinct; ad-hoc diagnostics cannot grant permanent app/T4 authority.
4. Failure JSON is closed and versioned: stable code, numeric exit, nonce/null, phase, dispatch_state, side_effects_possible, retryable:false, mismatch_fields, bounded message, mac:null. No content/result/proof appears. Unauthenticated consumer requests refuse before request/key FD read or protocol-2 relay; a nonce inside such an unread envelope is intentionally not echoed.
5. Catalog tokens are discovery-only, all current candidates nonselectable with null thumbnails. Catalog absence of images is not a capture success. Metadata-only first-use can show the builtin diagnostic policy; production policy loading requires explicit owner initialization. No CLI can write policy, bootstrap owner authority, reset the high-water state, supply a policy path or bypass consumer denials.
6. The host still needs an authenticated executor/controller session, reviewed stronger providers, owner self/helper exclusions, immutable policy/revision checks, live dispatch permit, deadline/kill/lock/TCC supervision and once-only response publication. None can be reconstructed from chat logs, a version, caller-supplied Allowed string or a matching proof.

## Final artifact results

- `./build.sh`: exit 0, both binaries universal x86_64 + arm64; strict ad-hoc signature verification passed.
- `swift test` and `./scripts/unit_test.sh`: each ran 62 XCTest cases, 0 failures. These are the same suite, not 124 distinct tests.
- `./scripts/selftest.sh`: 239 assertions passed, including core/client consumer lifecycle refusal, unread request FD, retired executable override in daemon=0/1, disabled aliases, MCP and batch; created/posted global event counters remained zero.
- Final `./scripts/identity_integration_test.sh` run on Apple Silicon recorded **21 passed, 5 skipped, 0 failed**. Four cases required missing identity or surface providers. The remaining case detected external pointer movement between passive snapshots. The fixture sent no pointer events.
- `./scripts/bg_selftest.sh`: the unchanged wrapper also ran the fixture suite successfully on the preceding universal build: 22 PASS, 4 provider SKIP, 0 FAIL. It is duplicate fixture coverage, not an additional independent suite. Final identity suite above covers the final helper/diagnostic changes.
- Machine-readable closed core schema is published in `docs/schemas/identity-proof.v1.schema.json` (entry points Request/Success). Error and owner-policy schemas are adjacent. Unreviewed attribution/composition/system-trust/context-provider evidence and transport-3/handshake schemas remain unfrozen and unsupported. The embedded core schema and published JSON were compared for equality.

- Installation succeeded. `xyzlcu --version` returned `xyzlcu 0.8.0`, and the SHA-256 checksums of the installed client and core matched the tested build.
- Passive checks through the installed client completed without requesting a new grant. The relay did not perform an Accessibility or ScreenCaptureKit operation.
- `check` reported `computerOperationsAvailable:false`, `consumerAvailable:false`, every route `available:false`, and empty type/key route orders despite granted TCC.
- The test-owned daemons stopped through their isolated sockets. An existing MCP stdio connection needs to reconnect to load a replacement executable.
- `git diff --check` passed. No workflow was added or run; release packaging is local and publication uses git/gh only.
