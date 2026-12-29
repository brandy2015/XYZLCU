import XCTest
@testable import IdentityProof

final class MCPDoctorTests: XCTestCase {
    func testRequestLinesCoverTheKnownProtocolAndReadOnlyTool() throws {
        let lines = MCPDoctor.requestLines(clientVersion: "0.14.1")
        XCTAssertEqual(lines.count, 7)
        let objects = try lines.map { try jsonObject($0) }
        XCTAssertEqual(objects.prefix(3).compactMap { ($0["params"] as? [String: Any])?["protocolVersion"] as? String }, MCPDoctor.protocolVersions)
        XCTAssertEqual(objects[3]["method"] as? String, "notifications/initialized")
        XCTAssertNil(objects[3]["id"])
        XCTAssertEqual(objects[4]["method"] as? String, "ping")
        XCTAssertEqual(objects[5]["method"] as? String, "tools/list")
        let call = objects[6]
        XCTAssertEqual(call["method"] as? String, "tools/call")
        let params = try XCTUnwrap(call["params"] as? [String: Any])
        XCTAssertEqual(params["name"] as? String, "focus_status")
        let arguments = try XCTUnwrap(params["arguments"] as? [String: Any])
        XCTAssertTrue(arguments.isEmpty)
    }

    func testHandshakeAcceptsEchoedVersionsAndReadOnlyStatus() throws {
        let exchange = MCPDoctor.assessExchange(stdout: try readyExchange(active: false), timedOut: false, childExit: 0, transportError: nil)
        XCTAssertEqual(exchange.mcp.status, "pass")
        XCTAssertFalse(exchange.mcp.hardFailure)
        XCTAssertEqual(exchange.mcp.acceptedProtocolVersions, MCPDoctor.protocolVersions)
        XCTAssertEqual(exchange.mcp.toolCount, 2)
        XCTAssertTrue(exchange.mcp.ping)
        XCTAssertFalse(exchange.mcp.usedDaemon)
        XCTAssertEqual(exchange.mcp.serverName, "xyzlcu")
        XCTAssertEqual(exchange.tool.status, "pass")
        XCTAssertEqual(exchange.tool.active, false)
        XCTAssertFalse(exchange.tool.hardFailure)
        XCTAssertTrue(exchange.tool.detail.contains("did not start focus"))
    }

    func testPingFailureDoesNotFailACompleteHandshake() throws {
        var lines = try readyLines(active: false)
        lines[3] = #"{"error":{"code":-32601,"message":"method not found"},"id":4,"jsonrpc":"2.0"}"#
        let exchange = MCPDoctor.assessExchange(stdout: lines.joined(separator: "\n"), timedOut: false, childExit: 0, transportError: nil)
        XCTAssertFalse(exchange.mcp.ping)
        XCTAssertFalse(exchange.mcp.hardFailure)
        XCTAssertEqual(exchange.tool.status, "pass")
    }

    func testFallbackProtocolVersionIsNotAccepted() throws {
        var lines = try readyLines(active: false)
        lines[0] = #"{"id":1,"jsonrpc":"2.0","result":{"protocolVersion":"2025-06-18","serverInfo":{"name":"xyzlcu","version":"0.14.1"}}}"#
        let exchange = MCPDoctor.assessExchange(stdout: lines.joined(separator: "\n"), timedOut: false, childExit: 0, transportError: nil)
        XCTAssertFalse(exchange.mcp.acceptedProtocolVersions.contains("2024-11-05"))
        XCTAssertTrue(exchange.mcp.hardFailure)
        XCTAssertEqual(exchange.tool.status, "fail")
    }

    func testToolErrorFailsTheReadOnlyLayer() throws {
        var lines = try readyLines(active: false)
        lines[5] = #"{"id":6,"jsonrpc":"2.0","result":{"content":[{"text":"focus failed","type":"text"}],"isError":true}}"#
        let exchange = MCPDoctor.assessExchange(stdout: lines.joined(separator: "\n"), timedOut: false, childExit: 0, transportError: nil)
        XCTAssertTrue(exchange.tool.hardFailure)
        XCTAssertTrue(exchange.tool.detail.contains("focus failed"))
        let report = MCPDoctor.assemble(binary: readyBinary(), mcp: exchange.mcp, tool: exchange.tool, registration: absentRegistration())
        XCTAssertEqual(report.exitCode, 1)
        XCTAssertEqual(report.object["ok"] as? Bool, false)
    }

    func testMissingRegistrationStaysAWarning() throws {
        let exchange = MCPDoctor.assessExchange(stdout: try readyExchange(active: true), timedOut: false, childExit: 0, transportError: nil)
        let report = MCPDoctor.assemble(binary: readyBinary(), mcp: exchange.mcp, tool: exchange.tool, registration: absentRegistration())
        XCTAssertEqual(report.exitCode, 0)
        XCTAssertEqual(report.object["ok"] as? Bool, true)
        XCTAssertEqual(report.object["sessionHint"] as? String, MCPDoctor.sessionHint)
        XCTAssertTrue((report.object["summary"] as? String)?.contains("Instant") == true)
        XCTAssertTrue((report.object["warnings"] as? [String])?.contains("registration") == true)
        let registration = try XCTUnwrap(report.object["layers"] as? [String: Any])["registration"] as? [String: Any]
        XCTAssertEqual(registration?["status"] as? String, "warn")
        XCTAssertEqual(registration?["registered"] as? Bool, false)
        XCTAssertEqual(registration?["sessionTypeDetected"] as? Bool, false)
        XCTAssertEqual(exchange.tool.active, true)
    }

    func testSkippedProbeFailsClosed() {
        let skipped = MCPDoctor.skippedProbe(reason: "Not started because the binary check failed.")
        let report = MCPDoctor.assemble(binary: MCPDoctor.assessBinary(runningPath: "?", resolvedPath: "", source: "unresolved", executable: false, versionStdout: nil, versionError: nil, signatureDisplay: "", verifyExit: nil), mcp: skipped.mcp, tool: skipped.tool, registration: absentRegistration())
        XCTAssertEqual(report.exitCode, 1)
        XCTAssertEqual(MCPDoctor.exitCode(binaryFail: true, mcpFail: false, toolFail: false), 1)
        XCTAssertEqual(MCPDoctor.exitCode(binaryFail: false, mcpFail: false, toolFail: false), 0)
    }

    func testVersionAndSignatureClassification() {
        XCTAssertEqual(MCPDoctor.parseVersionOutput("xyzlcu 0.14.1\n"), "0.14.1")
        XCTAssertEqual(MCPDoctor.parseVersionOutput("xyzlcu 0.14.0-dev.8.2\n"), "0.14.0-dev.8.2")
        XCTAssertNil(MCPDoctor.parseVersionOutput("xyzlcu-client 0.14.1\n"))
        let adHoc = MCPDoctor.assessBinary(runningPath: "/bin/xyzlcu-core", resolvedPath: "/bin/xyzlcu-core", source: "running-process", executable: true, versionStdout: "xyzlcu 0.14.1\n", versionError: nil, signatureDisplay: "Signature=adhoc\n", verifyExit: 0)
        XCTAssertEqual(adHoc.status, "pass")
        XCTAssertEqual(adHoc.signing, "ad-hoc")
        XCTAssertFalse(adHoc.hardFailure)
        XCTAssertTrue(adHoc.detail.contains("Ad-hoc"))
        let brokenAdHoc = MCPDoctor.classifySignature(display: "Signature=adhoc\n", verifyExit: 1)
        XCTAssertEqual(brokenAdHoc.signing, "ad-hoc")
        XCTAssertEqual(brokenAdHoc.status, "warn")
        let signed = MCPDoctor.classifySignature(display: "Authority=Developer ID\n", verifyExit: 0)
        XCTAssertEqual(signed.signing, "signed")
        XCTAssertEqual(signed.status, "pass")
        let unsigned = MCPDoctor.classifySignature(display: "code object is not signed at all\n", verifyExit: 1)
        XCTAssertEqual(unsigned.signing, "unsigned")
        XCTAssertEqual(unsigned.status, "warn")
        let unavailable = MCPDoctor.assessBinary(runningPath: "/bin/xyzlcu-core", resolvedPath: "/bin/xyzlcu-core", source: "running-process", executable: true, versionStdout: "xyzlcu 0.14.1\n", versionError: nil, signatureDisplay: "", verifyExit: nil)
        XCTAssertEqual(unavailable.signing, "unavailable")
        XCTAssertEqual(unavailable.status, "warn")
        XCTAssertFalse(unavailable.hardFailure)
    }

    func testActiveInstallIsPreferredBesideTheRunningBinaryOnly() {
        let active = "/Users/me/.local/bin/.xyzlcu-install/active/xyzlcu-core"
        let choice = MCPDoctorPaths.preferredCore(runningPath: "/Users/me/.local/bin/xyzlcu-core") { $0 == active }
        XCTAssertEqual(choice.path, active)
        XCTAssertEqual(choice.source, "active-install")
        let already = MCPDoctorPaths.preferredCore(runningPath: active) { _ in false }
        XCTAssertEqual(already.path, active)
        XCTAssertEqual(already.source, "active-install")
        let build = MCPDoctorPaths.preferredCore(runningPath: "/repo/build/xyzlcu-core") { $0 == "/repo/.xyzlcu-install/active/xyzlcu-core" }
        XCTAssertEqual(build.source, "running-process")
        XCTAssertEqual(build.path, "/repo/build/xyzlcu-core")
        XCTAssertEqual(MCPDoctorPaths.preferredCore(runningPath: "?") { _ in true }.source, "unresolved")
    }

    func testDoctorHomeOverrideStaysAbsolute() {
        let bad = MCPDoctorPaths.resolveHome(override: "relative", fallback: "/Users/me")
        XCTAssertNil(bad.path)
        XCTAssertTrue(bad.error?.contains("XYZLCU_DOCTOR_HOME") == true)
        XCTAssertNil(MCPDoctorPaths.resolveHome(override: "/", fallback: "/Users/me").path)
        XCTAssertEqual(MCPDoctorPaths.resolveHome(override: nil, fallback: "/Users/me").path, "/Users/me")
        XCTAssertEqual(MCPDoctorPaths.resolveHome(override: "/tmp/doctor-home", fallback: "/Users/me").path, "/tmp/doctor-home")
    }

    func testCodexConfigParsesServerRegistration() {
        let disabled = MCPDoctor.parseCodexConfig("""
        # comment
        [mcp_servers.other]
        command = "nope"
        enabled = true

        [mcp_servers.xyzlcu]
        command = "/opt/xyzlcu-core"
        args = ["mcp", "extra"]
        enabled = false # kept off

        [mcp_servers.xyzlcu.env]
        XYZLCU_DAEMON = "0"
        """)
        XCTAssertTrue(disabled.registered)
        XCTAssertEqual(disabled.enabledState, "false")
        XCTAssertEqual(disabled.command, "/opt/xyzlcu-core")
        XCTAssertEqual(disabled.args, ["mcp", "extra"])
        XCTAssertFalse(MCPDoctor.parseCodexConfig("[mcp_servers.notxyzlcu]\nenabled = true\n").registered)
        let quoted = MCPDoctor.parseCodexConfig("""
        [ "mcpServers" . "xyzlcu" ]
        command = '/opt/xyzlcu # core'
        """)
        XCTAssertTrue(quoted.registered)
        XCTAssertEqual(quoted.enabledState, "true")
        XCTAssertEqual(quoted.command, "/opt/xyzlcu # core")
        let mixed = MCPDoctor.parseCodexConfig("""
        [mcp_servers.xyzlcu]
        enabled = false
        [plugins."xyzlcu@local"]
        enabled = true
        """)
        XCTAssertEqual(mixed.enabledState, "false")
        XCTAssertTrue(mixed.registered)
    }

    func testRegistrationScanDiscardsPartialMatchesAtBudget() throws {
        func scan(_ object: Any) throws -> MCPDoctorJSONMatch {
            MCPDoctor.parseRegistrationJSON(try JSONSerialization.data(withJSONObject: object))
        }
        let entry = ["name": "xyzlcu"]
        var list: [Any] = [entry] + Array(repeating: 0, count: 9_997)
        let boundary = try scan(list)
        XCTAssertNil(boundary.error)
        XCTAssertTrue(boundary.registered)
        list.append(0)
        var deep: Any = "value"
        for _ in 0..<11 { deep = [deep] }
        XCTAssertTrue(try scan([entry, deep]).registered)
        for value in [list, [entry, [deep]]] {
            let match = try scan(value)
            XCTAssertEqual(match.error, "JSON exceeds the doctor scan budget")
            XCTAssertFalse(match.registered)
            XCTAssertNil(match.matchedName)
        }
    }

    func testMarketplaceAndCacheRegistration() {
        let listed = MCPDoctor.parseRegistrationJSON(Data(#"{"plugins":[{"name":"xyzlcu","enabled":true}]}"#.utf8))
        XCTAssertTrue(listed.registered)
        XCTAssertEqual(listed.enabledState, "true")
        let servers = MCPDoctor.parseRegistrationJSON(Data(#"{"mcpServers":{"xyzlcu":{"command":"/opt/xyzlcu-core"}}}"#.utf8))
        XCTAssertTrue(servers.registered)
        XCTAssertEqual(servers.enabledState, "true")
        let empty = MCPDoctor.parseRegistrationJSON(Data("[]".utf8))
        XCTAssertFalse(empty.registered)
        XCTAssertNil(empty.error)
        XCTAssertEqual(MCPDoctor.parseRegistrationJSON(Data("{".utf8)).error, "invalid JSON")
        let cache = MCPDoctorCacheFact(path: "/tmp/plugins", present: true, relativePaths: ["cache/demo/xyzlcu/1.0.0"])
        let layer = MCPDoctor.assessRegistration(codex: absent("codex-config"), marketplace: absent("agents-marketplace"), cache: cache)
        XCTAssertEqual(layer.status, "warn")
        XCTAssertTrue(layer.registered)
        XCTAssertEqual(layer.enabledState, "unknown")
        let manifest = MCPDoctorCacheFact(path: "/tmp/plugins", present: true, manifests: [
            MCPDoctorManifest(relativePath: "xyzlcu/plugin.json", data: Data(#"{"name":"xyzlcu","enabled":true}"#.utf8))
        ])
        let enabled = MCPDoctor.assessRegistration(codex: absent("codex-config"), marketplace: absent("agents-marketplace"), cache: manifest)
        XCTAssertEqual(enabled.status, "pass")
        XCTAssertEqual(enabled.enabledState, "true")
        let codex = MCPDoctorReadable(id: "codex-config", path: "/tmp/config.toml", present: true, body: Data("[mcp_servers.xyzlcu]\nenabled = false\n".utf8))
        let market = MCPDoctorReadable(id: "agents-marketplace", path: "/tmp/market.json", present: true, body: Data(#"{"plugins":[{"name":"xyzlcu","enabled":true}]}"#.utf8))
        let overridden = MCPDoctor.assessRegistration(codex: codex, marketplace: market, cache: cache)
        XCTAssertEqual(overridden.enabledState, "false")
        XCTAssertEqual(overridden.status, "warn")
        XCTAssertTrue(overridden.registered)
        XCTAssertFalse(MCPDoctor.pathRegistersXYZLCU("cache/notxyzlcu/plugin.json"))
        XCTAssertTrue(MCPDoctor.namesXYZLCU("xyzlcu-agent"))
        XCTAssertFalse(MCPDoctor.namesXYZLCU("xyzlcuous"))
    }

    private func readyBinary() -> MCPDoctorBinaryLayer {
        MCPDoctor.assessBinary(runningPath: "/tmp/bin/xyzlcu-core", resolvedPath: "/tmp/bin/xyzlcu-core",
                                source: "running-process", executable: true, versionStdout: "xyzlcu 0.14.1\n",
                                versionError: nil, signatureDisplay: "Signature=adhoc\n", verifyExit: 0)
    }

    func testCappedPluginScanDoesNotDowngradeRegisteredCodexConfig() throws {
        let codex = MCPDoctorReadable(id: "codex-config", path: "/tmp/config.toml", present: true,
                                      body: Data("[mcp_servers.xyzlcu]\ncommand = '/Users/me/.local/bin/xyzlcu'\nargs = ['mcp']\n".utf8))
        let capped = MCPDoctorCacheFact(path: "/tmp/plugins", present: true, note: "Scan stopped after 200 entries.")
        let layer = MCPDoctor.assessRegistration(codex: codex, marketplace: absent("agents-marketplace"), cache: capped)
        XCTAssertTrue(layer.registered)
        XCTAssertEqual(layer.enabledState, "true")
        XCTAssertEqual(layer.status, "pass")
        XCTAssertEqual(layer.sources.first { $0.id == "codex-plugins" }?.error, "Scan stopped after 200 entries.")
        let exchange = MCPDoctor.assessExchange(stdout: try readyExchange(active: true), timedOut: false, childExit: 0, transportError: nil)
        let report = MCPDoctor.assemble(binary: readyBinary(), mcp: exchange.mcp, tool: exchange.tool, registration: layer)
        XCTAssertFalse((report.object["warnings"] as? [String] ?? []).contains("registration"))

        // Not registered anywhere: the capped scan still leaves the warning in place.
        let unregistered = MCPDoctor.assessRegistration(codex: absent("codex-config"), marketplace: absent("agents-marketplace"), cache: capped)
        XCTAssertFalse(unregistered.registered)
        XCTAssertEqual(unregistered.status, "warn")

        // A real read error on a decisive config still downgrades a pass.
        let brokenMarket = MCPDoctorReadable(id: "agents-marketplace", path: "/tmp/market.json", present: true, error: "could not read the file")
        let degraded = MCPDoctor.assessRegistration(codex: codex, marketplace: brokenMarket, cache: capped)
        XCTAssertEqual(degraded.status, "warn")
    }

    private func absentRegistration() -> MCPDoctorRegistrationLayer {
        MCPDoctor.assessRegistration(codex: absent("codex-config"), marketplace: absent("agents-marketplace"),
                                      cache: MCPDoctorCacheFact(path: "/tmp/plugins", present: false))
    }

    private func absent(_ id: String) -> MCPDoctorReadable {
        MCPDoctorReadable(id: id, path: "/tmp/\(id)", present: false)
    }

    private func readyExchange(active: Bool) throws -> String {
        try readyLines(active: active).joined(separator: "\n")
    }

    private func readyLines(active: Bool) throws -> [String] {
        let versions = MCPDoctor.protocolVersions
        var lines: [String] = []
        for (offset, version) in versions.enumerated() {
            lines.append(try jsonLine([
                "jsonrpc": "2.0", "id": offset + 1,
                "result": ["protocolVersion": version, "serverInfo": ["name": "xyzlcu", "version": "0.14.1"]],
            ]))
        }
        lines.append(try jsonLine(["jsonrpc": "2.0", "id": 4, "result": [String: Any]()]))
        lines.append(try jsonLine(["jsonrpc": "2.0", "id": 5, "result": ["tools": [["name": "focus_status"], ["name": "check"]]]]))
        lines.append(try jsonLine([
            "jsonrpc": "2.0", "id": 6,
            "result": ["isError": false, "content": [["type": "text", "text": "{\"active\": \(active)}"]]],
        ]))
        return lines
    }

    private func jsonLine(_ object: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private func jsonObject(_ line: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }
}
