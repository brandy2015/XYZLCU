# Bounded MCP stdio framing — 0.14.0-dev.1

MCP stdio input is read in 16 KiB chunks. Each LF-delimited request
may contain up to 1,048,576 bytes before LF (CR, if present, counts).
The buffer is bounded by that limit; an oversized line is discarded
in full until LF or EOF. No prefix is passed to the command handler.
After LF the next independent request is parsed normally. The server
returns JSON-RPC error -32000 with null id for oversized frames.
Invalid UTF-8, malformed JSON and an unterminated nonempty line at EOF
return -32700; complete newline-terminated notifications retain existing
handling. CRLF and blank lines are supported. EOF exits normally;
non-EINTR read failures exit nonzero without executing a partial request.

This changes compatibility for clients that send oversized requests
or rely on executing a last request without LF. Existing screenshot
output and tool response size are not limited by this input budget.
No daemon-socket framing change, whole-command deadline, full JSON-RPC
schema validation or defense against indefinitely slow senders is claimed.
The budget is for logical pending input bytes, not total process RSS.

## Actual acceptance

2026-12-07 on the authorized Apple silicon MBP:
120/120 Swift unit tests passed, including five new framing tests.
They exercise fragmented/multiple lines, exact limit, discard across
100 chunks, byte-based UTF-8 framing and EOF rejection. CLI/MCP focus
policy regression passed.

The private MCP protocol test passed three groups: CRLF and exact
1 MiB acceptance, over-limit and 3 MiB rejection, malformed UTF-8/JSON
and recovery with no prefix response; oversized EOF refusal; 1,000
ordered ping requests and clean process exit. No application controls
or user window content are accessed in this protocol test.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    python3 scripts/mcp_line_framing_test.py .build/debug/xyzlcu-core
