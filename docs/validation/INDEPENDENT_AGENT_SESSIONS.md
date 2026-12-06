# Independent background agent sessions — 0.13.0-dev.1

## Usage

Each agent has a unique lowercase ASCII name (1–24 characters, start with
letter or digit, remaining letters/digits/underscore/hyphen). Example:

    XYZLCU_SESSION=asc-agent xyzlcu windows --app com.apple.Safari
    XYZLCU_SESSION=asc-agent xyzlcu focus start --window-id ACTUAL_WINDOW_ID --no-border
    XYZLCU_SESSION=asc-agent xyzlcu focus status
    XYZLCU_SESSION=asc-agent xyzlcu observe
    XYZLCU_SESSION=asc-agent xyzlcu set-text --role AXTextField --title "Exact field" "New value"
    XYZLCU_SESSION=asc-agent xyzlcu file-panel
    XYZLCU_SESSION=asc-agent xyzlcu focus stop

Use the actual window ID returned by windows. Never guess an ID or reuse
a different agent's name. To configure a separate MCP client, run:

    XYZLCU_SESSION=asc-agent xyzlcu mcp-config

The exported server name is xyzlcu-asc-agent and env includes the session
name; each named MCP has its own process and compact AX references.
CLI commands without XYZLCU_SESSION retain the existing default binding.
Named mode cannot be combined with XYZLCU_SOCKET or the shared daemon.
A named session never falls back to an unlocked operation if its target is
missing. A client must stop only its own session. Session names are
cooperative namespaces within one authenticated macOS user, not secrets or
different OS identities.

## Concurrency and input design

A per-session mutation flock protects binding changes and write commands.
All current-version focused writers, including the default session, also
acquire a common private per-PID application transaction flock. Different
PIDs can write concurrently; same-process windows serialize to protect
shared app focus and native menu state. Busy returns APP_TRANSACTION_BUSY
without dispatching a mutation. Starting with 0.13.0-dev.2, a focused document window also has
one cooperative reservation owner. Other current-version sessions cannot
bind or mutate that same window until its authoritative binding is
released or replaced. See EXCLUSIVE_WINDOW_OWNERSHIP.md for migration,
cleanup and identity limitations.

Async native AXPress workers inherit both locked open-file descriptions
via explicit spawn file actions, re-check their identity and release both
when the process exits. A blocked asynchronous provider can delay subsequent
writes and focus changes; do not retry blindly after timeout. The gate
cannot control work an external provider queues after its AX call returns.

Named operations use a restricted semantic AX command set. Direct text
replacement does not focus the field or post keyboard events; insertion
requires readable UTF-16 selection and caret verification. No global or
PID key typing, mouse event injection, shared clipboard, app activation,
generic coordinate click, drag, or app-wide menu command. Scroll without
AX support refuses instead of focusing a different control. Foreground
target or unavailable foreground identity causes named writes to yield.
Existing native-popup/file-panel target, discrete-input and enabled-control
checks are unchanged. Passive outside-window mouse movement can pass;
global event counters cannot reliably attribute active typing/clicks to a
particular app, so these specialized routes may still refuse.
Provider AX actions themselves can change app state; the API does not
guarantee a provider never brings itself forward.

The same-account file system is not a security sandbox. Older binaries,
non-focused legacy commands, other automation tools and human actions do
not participate in this cooperative app gate. Use the updated named mode
for concurrent agents. No new macOS permissions are requested.

## Actual MBP verification

- Real owned AppKit fixture processes, two windows each; three independent
  named bindings; same-PID window-specific writes; different-PID parallel
  writes; MCP routing; no fixture activation.
- Shared app gate blocked concurrent named and isolated default-focus
  writers. The different app still accepted AX writes during the lock.
- Native asynchronous fixture button retained the app/session flocks beyond
  initiating CLI lifetime; released after the provider returned.
- Invalid/missing session and unsafe routes fail closed. Namespace path
  validation disallows path traversal and symlinks.
- Both real AppKit file-panel selection/confirmation routes still pass;
  wrong-file refusal remains. Existing focus, border, switch, stale-target,
  input isolation and binding failure acceptance checks remain.
- Safari monthly/annual subscription screenshot panel had disabled OK
  despite correct selected path in previous validation. This is not fixed
  by session isolation. Do not force disabled controls or claim uploaded.

Run on the authorized MBP:

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --file-panel
    python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --focus

Only disposable fixtures, no real user content, no global input.
See actual generated reports in build/ and release validation logs.

Final debug validation on the authorized Apple silicon MBP: 101/101 IdentityProof tests, 17/17 agent-session integration checks, 12/12 native file-panel regression checks, 20/20 existing focus integration checks, and CLI/MCP focus-policy regression passed. The final two integration regressions were run immediately before the final version/foreground-identity test refinements. Initial MCP fixture parser failed on pretty-printed JSON; fixed and reran successfully.
