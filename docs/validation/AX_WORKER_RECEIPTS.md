# Scoped asynchronous AX receipts — 0.13.0-dev.4

A scoped asynchronous AXPress now returns taskId and completionQuery.
Inspect the latest retained receipt from the same session namespace:

    XYZLCU_SESSION=agent-a xyzlcu worker-status
    XYZLCU_SESSION=agent-a xyzlcu worker-status TASK_UUID

MCP worker_status accepts optional task_id. Unscoped legacy async presses
do not produce this receipt. A native popup selection can create a
receipt for its opening worker; query it independently with worker-status.
The opening worker's outcome is not the selected item's outcome.

Phases: prepared, invoking, axReturned, providerError,
refusedBeforeInvocation, launchFailed. The worker publishes invoking
before its AXPress, and the returned AX status after the call.
A crash, early preflight failure, or failed receipt write can leave
prepared or invoking; elapsed time cannot establish liveness or
completion. Terminal denotes a recorded local phase, not confirmed
business effect or proof of worker exit. The receipt contains task,
session, target PID/window, phase, timestamps and optional worker PID
and AX code, not the input label, text or credentials. One latest
receipt is retained; a later eligible async action replaces it.

A nonterminal record or providerError requires explicit acknowledgment
before another async dispatch in that namespace. After independently
observing the intended target state, the operator may run:

    XYZLCU_SESSION=agent-a xyzlcu worker-ack TASK_UUID --accept-uncertainty

This requires the exact retained UUID and acquisition of both original
namespace and application gates; it cannot bypass an active worker.
It preserves the original phase and records an acknowledgment timestamp.
No AX mutation, cancellation, kill, forced unlock or retry is performed.
A provider may continue work after the local AX call returns; a free
gate does not prove that provider-side work stopped. Never replay an
ambiguous action on the strength of a receipt or acknowledgment alone.
Other synchronous commands still follow their existing transaction and
identity checks. This is not a universal quarantine across all clients.
No hard worker deadline or automatic crash recovery is implemented.

## Actual MBP validation

Initial integration exposed a slow fixture action that finished in
AppKit while AX returned -25204. The initial expectation of AX success
was incorrect. The revised test preserves the actual code, independently
reads the observed fixture effect, and separately exercises a fast
successful action with exactly one counter increment.

104 unit tests and CLI/MCP focus policy passed. 27/27 named-session
integration checks passed, including in-flight query, namespace
isolation, held-gate acknowledgment refusal, both locks retained
through async worker lifetime, -25204 with independently observed
effect, blocked follow-up async action, explicit acknowledgment,
dedicated MCP status query, and simulated interrupted receipt recovery.
The interruption is a synthetic record in a disposable test namespace;
no real production worker was killed. Test fixture apps stayed
background; no global key/mouse input was posted.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --file-panel
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --focus
