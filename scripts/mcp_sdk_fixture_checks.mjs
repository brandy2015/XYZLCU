// Optional acceptance only. Launch through identity_integration_test.py.
// The explicitly supplied test project owns all Node dependencies.
import assert from "node:assert/strict"
import { readFileSync, realpathSync } from "node:fs"
import { createRequire } from "node:module"
import { dirname, join, resolve, sep } from "node:path"

const [core, nonce, project] = process.argv.slice(2)
assert.ok(core && nonce && project && /^[a-f0-9]{32}$/.test(nonce))
const home = realpathSync(process.env.HOME)
assert.equal(home, realpathSync(process.env.CFFIXED_USER_HOME))
const work = dirname(home)
assert.equal(home, join(work, "home"))
assert.match(work, /\/xyzlcu-identity-[^/]+$/)
const readFixture = () => JSON.parse(readFileSync(join(work, "state.json"), "utf8"))
const original = readFixture()
assert.equal(original.runID, nonce)
assert.equal(original.bundlePath, join(work, "XYZLCUIdentityFixture.app"))
assert.equal(original.everFrontmost, false)
assert.equal(new Set(original.windowIDs).size, 2)
assert.ok(original.titles.every(title => title.includes(nonce)))

const root = realpathSync(project)
const fromProject = createRequire(join(root, "package.json"))
function dependency(name) {
    const modulePath = realpathSync(fromProject.resolve(name))
    assert.ok(modulePath.startsWith(join(root, "node_modules") + sep))
    return fromProject(modulePath)
}
const { Ajv } = dependency("ajv")
const clients = [
    [dependency("@modelcontextprotocol/sdk/client/index.js"), dependency("@modelcontextprotocol/sdk/client/stdio.js")],
    [dependency("@modelcontextprotocol/client"), dependency("@modelcontextprotocol/client/stdio")],
]

// Compile the schemas actually received through both SDKs. Cross-argument
// rules and byte limits are tested separately against the command runtime.
function checkInputs(inputs) {
    const table = { table_id: "orders" }
    const suffix = "@11223344-abcd-4321-9876-aabbccddeeff"
    const ref = "#1" + suffix
    const since = "2a".repeat(32)
    const cases = [
        ["table_rows", true, [table, { ...table, row_offset: 0, row_limit: 50 },
            { ...table, select_index: 0, expected_cell: "第一行" },
            ...[0, 0.25, 1].map(scroll_fraction => ({ ...table, scroll_fraction }))]],
        ["table_rows", false, [{}, { table_id: "" }, { table_id: "a".repeat(257) },
            ...[{ row_offset: -1 }, { row_limit: 0 }, { row_limit: 51 }, { row_limit: 1.5 },
                { row_limit: true }, { select_index: -1 }, { select_index: 1.5 }, { select_index: "0" },
                { expected_cell: "" }, { scroll_fraction: -0.1 }, { scroll_fraction: 1.1 },
                { scroll_fraction: false }, { other: true }].map(extra => ({ ...table, ...extra }))]],
        ["verify_text", true, [{ ref, expected: "" }, { ref: "#10000" + suffix, expected: "a\nb" }]],
        ["verify_text", false, [{ ref, expected: "\0" }, { ref, expected: "a".repeat(65537) },
            ...["#1", "#0" + suffix, "#01" + suffix, "#10001" + suffix, ref.toUpperCase(), ref + "\n"]
                .map(ref => ({ ref, expected: "" }))]],
        ["observe", true, [{}, { delta: true, since, wait_change_ms: 2000, max: 300, guard_refs: true }]],
        ["observe", false, [{ since: since.toUpperCase() }, { since: since.slice(1) }, { wait_change_ms: 0 },
            { wait_change_ms: 2001 }, { pid: 2147483648 }, { max: 0 }, { guard_ref: true }]],
    ]
    let count = 0
    for (const [name, expected, examples] of cases) {
        for (const value of examples) {
            assert.equal(inputs.get(name)(value), expected, name + " input case " + count)
            count++
        }
    }
    return count
}

async function exercise(index, { Client }, { StdioClientTransport }, named) {
    const client = new Client({ name: "xyzlcu-sdk-acceptance", version: "1.0.0" }, { capabilities: {} })
    const env = { PATH: process.env.PATH, HOME: home, CFFIXED_USER_HOME: home, XYZLCU_DAEMON: "0",
        XYZLCU_AUTOSTART: "0", XYZLCU_PREWARM: "0", XYZLCU_STREAM: "0", XYZLCU_PROBE: "0" }
    if (named) env.XYZLCU_SESSION = "sdk-" + index + "-" + nonce.slice(0, 8)
    else env.XYZLCU_SOCKET = join(work, "test.sock")
    const transport = new StdioClientTransport({ command: resolve(core), args: ["mcp"], env })
    const validate = new Map()
    async function read(name, args = {}) {
        const result = await client.callTool({ name, arguments: args })
        assert.equal(result.isError, false, name)
        assert.equal(result.content.length, 1)
        assert.equal(result.content[0].type, "text")
        const text = JSON.parse(result.content[0].text)
        if (validate.has(name)) {
            assert.deepEqual(result.structuredContent, text)
            assert.ok(validate.get(name)(result.structuredContent), name)
        } else assert.ok(!("structuredContent" in result))
        return text
    }
    let binding
    try {
        await client.connect(transport)
        assert.equal(client.getServerVersion().name, "xyzlcu")
        const { tools } = await client.listTools()
        const ajv = new Ajv({ strict: true })
        const inputs = new Map()
        assert.equal(new Set(tools.map(tool => tool.name)).size, tools.length)
        for (const tool of tools) {
            inputs.set(tool.name, ajv.compile(tool.inputSchema))
            if (tool.outputSchema) validate.set(tool.name, ajv.compile(tool.outputSchema))
        }
        assert.deepEqual([...validate.keys()].sort(), ["focus_status", "verify_text"])
        const inputCases = checkInputs(inputs)
        assert.equal(tools.some(tool => tool.name === "ocr"), !named)
        assert.equal((await read("focus_status")).active, false)
        if (named) {
            assert.equal((await read("check", { permission: "accessibility" })).accessibility, true)
            const { pid, windowIDs } = original
            const current = readFixture()
            assert.equal(current.runID, nonce)
            assert.equal(current.pid, pid)
            assert.equal(current.everFrontmost, false)
            assert.deepEqual(current.windowIDs, windowIDs)
            const windowID = windowIDs[index]
            binding = await read("focus", { action: "start", pid, window_id: windowID, no_border: true })
            assert.ok(binding.available && binding.session)
            const active = await read("focus_status")
            assert.equal(active.session, binding.session)
            assert.equal(active.windowId, windowID)
            assert.equal(active.pid, pid)
            const view = await read("observe", { guard_refs: true, controls_only: true })
            assert.ok(view.refsAvailable && view.guardedRefs && !view.truncated && !view.resourcePartial)
            const rows = view.elements.filter(item => item.role === "AXTextField" && item.enabled)
            assert.equal(rows.length, 1)
            const [{ ref, windowId, pid: owner }] = rows
            assert.equal(windowId, windowID)
            assert.equal(owner, pid)
            assert.match(ref, /^#[1-9]\d*@[0-9a-f-]{36}$/)
            for (const [expected, status] of [[original.text[index], "matched"], ["unrelated-private-text", "different"]]) {
                const receipt = await read("verify_text", { ref, expected })
                assert.equal(receipt.status, status)
                assert.equal(receipt.verified, status === "matched")
                assert.equal(receipt.dispatched, false)
                assert.ok(!JSON.stringify(receipt).includes(expected))
                assert.ok(!JSON.stringify(receipt).includes(original.text[index]))
            }
        }
        const error = await client.callTool({ name: "verify_text", arguments: { ref: "#1", expected: "private-marker" } })
        assert.equal(error.isError, true)
        assert.ok(!("structuredContent" in error))
        assert.ok(!JSON.stringify(error).includes("private-marker"))
        return { generation: index + 1, named, tools: tools.length, outputs: validate.size, inputCases }
    } finally {
        try {
            if (binding) {
                const status = await read("focus_status")
                assert.equal(status.session, binding.session)
                assert.equal(status.windowId, original.windowIDs[index])
                assert.equal(status.pid, original.pid)
                assert.equal((await read("focus", { action: "stop" })).stopped, true)
                assert.equal((await read("focus_status")).active, false)
            }
        } finally {
            await client.close()
        }
    }
}

const reports = []
for (const [index, sdk] of clients.entries()) {
    for (const named of [false, true]) reports.push(await exercise(index, ...sdk, named))
}
console.log(JSON.stringify(reports))
