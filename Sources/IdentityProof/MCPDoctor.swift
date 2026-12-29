import Foundation
import CoreFoundation

/// Local MCP readiness report. A missing or disabled client registration is a
/// warning and does not change the exit code. Exit 1 is reserved for a binary
/// that cannot be run, an MCP stdio handshake that does not accept the known
/// protocol versions and return tools/list, or a failed read-only focus_status.
public enum MCPDoctor {
    public static let protocolVersions = ["2024-11-05", "2025-03-26", "2025-06-18"]
    public static let pingID = 4
    public static let toolsListID = 5
    public static let focusStatusID = 6
    public static let codexConfigByteLimit = 1024 * 1024
    public static let marketplaceByteLimit = 1024 * 1024
    public static let manifestByteLimit = 256 * 1024
    public static let cacheEntryLimit = 200
    public static let cacheDepthLimit = 6
    public static let cacheManifestLimit = 40
    public static let sessionHint = "ChatGPT Instant and High chats do not execute local MCP servers. This check cannot see that session type from disk. Use Codex or local Work, or a Secure MCP Tunnel, when the chat must call xyzlcu."

    public static func exitCode(binaryFail: Bool, mcpFail: Bool, toolFail: Bool) -> Int32 {
        (binaryFail || mcpFail || toolFail) ? 1 : 0
    }

    public static func requestLines(clientVersion: String) -> [String] {
        var lines: [String] = []
        func add(_ object: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
                  let text = String(data: data, encoding: .utf8) else { return }
            lines.append(text)
        }
        for (offset, protocolVersion) in protocolVersions.enumerated() {
            add([
                "jsonrpc": "2.0",
                "id": offset + 1,
                "method": "initialize",
                "params": [
                    "protocolVersion": protocolVersion,
                    "capabilities": [String: Any](),
                    "clientInfo": ["name": "xyzlcu-doctor", "version": clientVersion],
                ],
            ])
        }
        add(["jsonrpc": "2.0", "method": "notifications/initialized"])
        add(["jsonrpc": "2.0", "id": pingID, "method": "ping"])
        add(["jsonrpc": "2.0", "id": toolsListID, "method": "tools/list"])
        add([
            "jsonrpc": "2.0",
            "id": focusStatusID,
            "method": "tools/call",
            "params": ["name": "focus_status", "arguments": [String: Any]()],
        ])
        return lines.count == 7 ? lines : []
    }

    public static func parseVersionOutput(_ stdout: String) -> String? {
        guard let line = stdout.split(whereSeparator: \.isNewline).first else { return nil }
        let text = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "xyzlcu "
        guard text.hasPrefix(prefix) else { return nil }
        let value = String(text.dropFirst(prefix.count))
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.-+_")
        guard !value.isEmpty, value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return value
    }

    public static func classifySignature(display: String, verifyExit: Int32?) -> (signing: String, status: String, note: String) {
        let adHoc = display.contains("Signature=adhoc")
        let unsigned = display.localizedCaseInsensitiveContains("not signed")
        if adHoc {
            let note = "Ad-hoc signature. It has no Developer ID or notarization. A change of signature, install path, or host can make macOS reassess Accessibility."
            if verifyExit == nil || verifyExit == 0 {
                return ("ad-hoc", "pass", note)
            }
            return ("ad-hoc", "warn", note + " codesign --verify --strict exited \(verifyExit ?? 1).")
        }
        if verifyExit == 0 {
            if display.contains("Authority=Developer ID Application:") {
                let team = display.split(whereSeparator: \.isNewline)
                    .first { $0.hasPrefix("TeamIdentifier=") }
                    .map { String($0.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespaces) }
                let teamText = team.map { " (TeamIdentifier=\($0))" } ?? ""
                return ("signed", "pass",
                         "Developer ID Application signature\(teamText); codesign --verify --strict accepted this binary. The identity stays the same across upgrades, so macOS Accessibility grants persist.")
            }
            return ("signed", "pass", "codesign --verify --strict accepted this binary.")
        }
        if unsigned {
            return ("unsigned", "warn", "codesign reports that this binary is not signed.")
        }
        if let verifyExit, verifyExit != 0 {
            let first = display.split(whereSeparator: \.isNewline).first.map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "codesign failed"
            return ("invalid", "warn", "codesign --verify --strict exited \(verifyExit). \(clip(first, 180))")
        }
        return ("unavailable", "warn", "codesign did not run, so the signature was not checked.")
    }

    public static func assessBinary(runningPath: String, resolvedPath: String, source: String, executable: Bool,
                                    versionStdout: String?, versionError: String?, signatureDisplay: String,
                                    verifyExit: Int32?) -> MCPDoctorBinaryLayer {
        let signature = classifySignature(display: signatureDisplay, verifyExit: verifyExit)
        let parsed = versionStdout.flatMap(parseVersionOutput)
        var failure = versionError
        if executable && parsed == nil && failure == nil {
            failure = "Version probe returned an unrecognized version string."
        }
        let hardFailure = !executable || parsed == nil
        let status = hardFailure ? "fail" : (signature.status == "warn" ? "warn" : "pass")
        var parts: [String] = []
        if !executable || source == "unresolved" {
            parts.append("Could not execute an xyzlcu-core binary.")
            if !runningPath.isEmpty { parts.append("Running path: \(runningPath).") }
        } else {
            parts.append("Using \(resolvedPath) (\(source)).")
            if resolvedPath != runningPath && !runningPath.isEmpty {
                parts.append("This doctor process is \(runningPath).")
            }
            if let parsed { parts.append("Version \(parsed).") }
            if let failure { parts.append(failure) }
            parts.append(signature.note)
        }
        return MCPDoctorBinaryLayer(status: status, path: resolvedPath, source: source, runningPath: runningPath,
                                     version: parsed, signing: signature.signing, detail: parts.joined(separator: " "),
                                     hardFailure: hardFailure)
    }

    public static func skippedProbe(reason: String) -> (mcp: MCPDoctorMCPLayer, tool: MCPDoctorToolLayer) {
        let mcp = MCPDoctorMCPLayer(status: "fail", acceptedProtocolVersions: [], toolCount: nil, ping: false,
                                     serverName: nil, serverVersion: nil, usedDaemon: false, timedOut: false,
                                     childExit: nil, detail: reason, hardFailure: true)
        let tool = MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil, detail: reason, hardFailure: true)
        return (mcp, tool)
    }

    public static func assessExchange(stdout: String, timedOut: Bool, childExit: Int32?, transportError: String?) -> (mcp: MCPDoctorMCPLayer, tool: MCPDoctorToolLayer) {
        var byID: [Int: [String: Any]] = [:]
        var unparsed = 0
        for line in stdout.split(whereSeparator: \.isNewline) {
            let text = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            guard let data = text.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                unparsed += 1
                continue
            }
            if let id = jsonInt(object["id"]) { byID[id] = object }
        }
        var transport = transportError
        if unparsed > 0 && byID[toolsListID] == nil {
            let extra = "A response line was not JSON."
            transport = transport.map { $0 + " " + extra } ?? extra
        }
        var accepted: [String] = []
        var serverName: String?
        var serverVersion: String?
        if transport == nil {
            for (offset, protocolVersion) in protocolVersions.enumerated() {
                guard let object = byID[offset + 1], object["error"] == nil,
                      let result = object["result"] as? [String: Any] else { continue }
                if result["protocolVersion"] as? String == protocolVersion { accepted.append(protocolVersion) }
                if let info = result["serverInfo"] as? [String: Any] {
                    if let name = info["name"] as? String { serverName = name }
                    if let value = info["version"] as? String { serverVersion = value }
                }
            }
        }
        let ping = byID[pingID].map { $0["error"] == nil && $0["result"] != nil } ?? false
        var toolCount: Int?
        var names = Set<String>()
        if transport == nil, let object = byID[toolsListID], object["error"] == nil,
           let result = object["result"] as? [String: Any], let tools = result["tools"] as? [Any] {
            toolCount = tools.count
            for tool in tools {
                if let dict = tool as? [String: Any], let name = dict["name"] as? String { names.insert(name) }
            }
        }
        let complete = transport == nil && accepted == protocolVersions && toolCount != nil && serverName == "xyzlcu"
        let mcpDetail: String
        if let transport {
            mcpDetail = transport
        } else if accepted != protocolVersions {
            let listed = accepted.isEmpty ? "none" : accepted.joined(separator: ", ")
            mcpDetail = "Accepted protocol versions: \(listed). Expected \(protocolVersions.joined(separator: ", "))."
        } else if toolCount == nil {
            mcpDetail = "initialize succeeded and tools/list did not return a tool list."
        } else if serverName != "xyzlcu" {
            mcpDetail = "MCP serverInfo name was \(serverName ?? "missing")."
        } else {
            var text = "Handshake accepted \(accepted.joined(separator: ", ")). tools/list returned \(toolCount!) tools."
            text += ping ? " ping succeeded." : " ping returned no result."
            if timedOut { text += " The child was stopped after the response." }
            mcpDetail = text
        }
        let mcp = MCPDoctorMCPLayer(status: complete ? "pass" : "fail", acceptedProtocolVersions: accepted,
                                     toolCount: toolCount, ping: ping, serverName: serverName, serverVersion: serverVersion,
                                     usedDaemon: false, timedOut: timedOut, childExit: childExit, detail: mcpDetail,
                                     hardFailure: !complete)
        let tool = assessTool(byID[focusStatusID], names: names, handshakeComplete: complete)
        return (mcp, tool)
    }

    public static func parseCodexConfig(_ text: String) -> MCPDoctorCodexConfig {
        struct Item {
            var name: String
            var kind: String
            var enabled: Bool?
            var explicit: Bool
            var command: String?
            var args: [String]
        }
        var items: [Item] = []
        var activeName: String?
        var activeKind: String?
        func ensure(_ name: String, _ kind: String) {
            if !items.contains(where: { $0.name == name && $0.kind == kind }) {
                items.append(Item(name: name, kind: kind, enabled: nil, explicit: false, command: nil, args: []))
            }
        }
        func update(_ body: (inout Item) -> Void) {
            guard let name = activeName, let kind = activeKind,
                  let index = items.lastIndex(where: { $0.name == name && $0.kind == kind }) else { return }
            body(&items[index])
        }
        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let stripped = stripComment(String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines))
            if stripped.isEmpty { continue }
            if stripped.hasPrefix("["), stripped.hasSuffix("]") {
                let inner = String(stripped.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                guard let keys = parseTableKeys(inner) else {
                    activeName = nil
                    activeKind = nil
                    continue
                }
                if let name = serverName(keys) {
                    ensure(name, "server")
                    activeName = name
                    activeKind = keys.count == 2 ? "server" : nil
                } else if let name = pluginName(keys) {
                    ensure(name, "plugin")
                    activeName = name
                    activeKind = keys.count == 2 ? "plugin" : nil
                } else {
                    activeName = nil
                    activeKind = nil
                }
                continue
            }
            guard activeKind != nil, let assignment = splitAssignment(stripped) else { continue }
            if assignment.key == "enabled" {
                if assignment.value == "true" { update { $0.enabled = true; $0.explicit = true } }
                else if assignment.value == "false" { update { $0.enabled = false; $0.explicit = true } }
            } else if assignment.key == "command" {
                if let command = decodeCommand(assignment.value) { update { $0.command = command } }
            } else if assignment.key == "args" {
                if let args = parseStringArray(assignment.value) { update { $0.args = args } }
            }
        }
        let servers = items.filter { $0.kind == "server" }
        let plugins = items.filter { $0.kind == "plugin" }
        // The exact xyzlcu server decides this file. A disabled server stays
        // disabled when another plugin table in the same file is enabled.
        let exact = servers.first { $0.name.compare("xyzlcu", options: [.caseInsensitive]) == .orderedSame }
        let pool: [Item] = exact.map { [$0] } ?? (servers.isEmpty ? plugins : servers)
        let reduced = reduceMatches(pool.map { (name: $0.name, enabled: $0.enabled, explicit: $0.explicit) })
        let preferred = exact ?? servers.first
        return MCPDoctorCodexConfig(registered: reduced.registered, enabledState: reduced.enabledState,
                                     matchedName: preferred?.name ?? reduced.matchedName,
                                     command: preferred?.command, args: preferred?.args ?? [])
    }

    public static func parseRegistrationJSON(_ data: Data) -> MCPDoctorJSONMatch {
        if data.isEmpty {
            return MCPDoctorJSONMatch(registered: false, enabledState: "false", matchedName: nil, error: nil)
        }
        guard data.count <= marketplaceByteLimit else {
            return MCPDoctorJSONMatch(registered: false, enabledState: "false", matchedName: nil, error: "JSON exceeds the doctor size budget")
        }
        guard let value = try? JSONSerialization.jsonObject(with: data) else {
            return MCPDoctorJSONMatch(registered: false, enabledState: "false", matchedName: nil, error: "invalid JSON")
        }
        struct Match { var name: String; var enabled: Bool?; var explicit: Bool }
        var matches: [Match] = []
        var nodes = 0
        func add(_ name: String, _ dict: [String: Any]?) {
            let field = dict.map(enabledField) ?? (nil, false)
            matches.append(Match(name: name, enabled: field.0, explicit: field.1))
        }
        func walk(_ value: Any, depth: Int) -> Bool {
            guard nodes < 10_000, depth <= 12 else { return false }
            nodes += 1
            if let array = value as? [Any] {
                guard array.count <= 10_000 - nodes else { return false }
                for item in array {
                    guard walk(item, depth: depth + 1) else { return false }
                }
                return true
            }
            guard let dict = value as? [String: Any] else { return true }
            guard dict.count <= 10_000 - nodes else { return false }
            for field in ["name", "id", "identifier", "plugin", "server"] {
                if let raw = dict[field] as? String, namesXYZLCU(raw) { add(raw, dict) }
            }
            for (key, child) in dict {
                if ["mcpServers", "mcp_servers", "servers", "plugins"].contains(key), let table = child as? [String: Any] {
                    guard table.count < 10_000 - nodes else { return false }
                    for (name, entry) in table where namesXYZLCU(name) {
                        add(name, entry as? [String: Any])
                    }
                }
                guard walk(child, depth: depth + 1) else { return false }
            }
            return true
        }
        guard walk(value, depth: 0) else {
            return MCPDoctorJSONMatch(registered: false, enabledState: "false", matchedName: nil, error: "JSON exceeds the doctor scan budget")
        }
        let reduced = reduceMatches(matches.map { (name: $0.name, enabled: $0.enabled, explicit: $0.explicit) })
        return MCPDoctorJSONMatch(registered: reduced.registered, enabledState: reduced.enabledState,
                                   matchedName: reduced.matchedName, error: nil)
    }

    public static func pathRegistersXYZLCU(_ relativePath: String) -> Bool {
        relativePath.split(separator: "/").contains { namesXYZLCU(String($0)) }
    }

    public static func namesXYZLCU(_ name: String) -> Bool {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.isEmpty { return false }
        if value == "xyzlcu" || value.hasPrefix("xyzlcu-") || value.hasPrefix("xyzlcu@") { return true }
        return value.split(whereSeparator: { $0 == "@" || $0 == "/" || $0 == ":" }).contains("xyzlcu")
    }

    public static func registrationUnavailable(message: String) -> MCPDoctorRegistrationLayer {
        MCPDoctorRegistrationLayer(status: "warn", registered: false, enabledState: "false", detail: message, sources: [])
    }

    public static func assessRegistration(codex: MCPDoctorReadable, marketplace: MCPDoctorReadable, cache: MCPDoctorCacheFact) -> MCPDoctorRegistrationLayer {
        let codexSource = configSource(codex, parser: { body in
            guard let text = String(data: body, encoding: .utf8) else {
                return .failure("file is not UTF-8")
            }
            let parsed = parseCodexConfig(text)
            let detail = parsed.registered
                ? "matched \(parsed.matchedName ?? "xyzlcu") enabled=\(parsed.enabledState)" + (parsed.command.map { " command=\($0)" } ?? "")
                : "xyzlcu is not listed"
            return .parsed(parsed.registered, parsed.enabledState, parsed.command, parsed.args, detail)
        })
        let marketSource = configSource(marketplace, parser: { body in
            let parsed = parseRegistrationJSON(body)
            if let error = parsed.error { return .failure(error) }
            let detail = parsed.registered ? "matched \(parsed.matchedName ?? "xyzlcu") enabled=\(parsed.enabledState)" : "xyzlcu is not listed"
            return .parsed(parsed.registered, parsed.enabledState, nil, [], detail)
        })
        let cacheSource = cacheLayerSource(cache)
        let sources = [codexSource, marketSource, cacheSource]
        let decisive = [codexSource, marketSource]
        let decisiveOn = decisive.filter { $0.registered && $0.error == nil && $0.enabledState != "false" }
        let decisiveOff = decisive.filter { $0.registered && $0.error == nil && $0.enabledState == "false" }
        let registered: Bool
        let enabledState: String
        var status: String
        if codexSource.registered && codexSource.error == nil && codexSource.enabledState == "false" {
            // Codex config.toml is the client that actually launches the server.
            registered = true
            enabledState = "false"
            status = "warn"
        } else if !decisiveOn.isEmpty {
            registered = true
            enabledState = "true"
            status = "pass"
        } else if !decisiveOff.isEmpty {
            registered = true
            enabledState = "false"
            status = "warn"
        } else if cacheSource.registered {
            registered = true
            enabledState = cacheSource.enabledState
            status = cacheSource.enabledState == "true" ? "pass" : "warn"
        } else {
            registered = false
            enabledState = "false"
            status = "warn"
        }
        // A capped or incomplete scan of the optional plugin cache is recorded on that source,
        // but it does not downgrade a registration that a decisive client config already
        // confirms as registered and enabled. Other read errors still downgrade to "warn".
        let sourceErrors = sources.compactMap { $0.error }
        let onlyCacheScanCapped = sourceErrors.allSatisfy { $0.contains("Scan stopped after") }
            && cacheSource.error?.contains("Scan stopped after") == true
            && codexSource.error == nil && marketSource.error == nil
        if !sourceErrors.isEmpty && status == "pass" && !(registered && enabledState == "true" && onlyCacheScanCapped) {
            status = "warn"
        }
        let headline: String
        if registered && enabledState == "true" && status == "pass" {
            headline = "xyzlcu is registered and enabled."
        } else if registered && enabledState == "true" {
            headline = "xyzlcu is registered. A checked file could not be read completely."
        } else if registered && enabledState == "false" {
            headline = "xyzlcu is registered and disabled."
        } else if registered && enabledState == "unknown" {
            headline = "xyzlcu appears in the plugin cache without an enabled flag."
        } else {
            headline = "xyzlcu is not registered in the checked files."
        }
        let errors = sources.compactMap { source -> String? in
            guard let error = source.error else { return nil }
            return source.id + ": " + error
        }
        let detail = errors.isEmpty ? headline : headline + " " + errors.joined(separator: " ")
        return MCPDoctorRegistrationLayer(status: status, registered: registered, enabledState: enabledState, detail: detail, sources: sources)
    }

    public static func assemble(binary: MCPDoctorBinaryLayer, mcp: MCPDoctorMCPLayer, tool: MCPDoctorToolLayer,
                                registration: MCPDoctorRegistrationLayer) -> (exitCode: Int32, object: [String: Any]) {
        let code = exitCode(binaryFail: binary.hardFailure, mcpFail: mcp.hardFailure, toolFail: tool.hardFailure)
        let headline: String
        if binary.hardFailure { headline = "The XYZLCU binary check failed." }
        else if mcp.hardFailure { headline = "The MCP stdio handshake failed." }
        else if tool.hardFailure { headline = "The read-only focus_status call failed." }
        else { headline = "The MCP server answered." }
        let summary = headline + " " + registration.detail + " " + sessionHint
        var warnings: [String] = []
        if binary.status == "warn" { warnings.append("binary") }
        if mcp.status == "warn" { warnings.append("mcp") }
        if tool.status == "warn" { warnings.append("tool") }
        if registration.status == "warn" { warnings.append("registration") }
        let object: [String: Any] = [
            "ok": code == 0,
            "command": "doctor --mcp",
            "exitCode": Int(code),
            "summary": summary,
            "sessionHint": sessionHint,
            "warnings": warnings,
            "layers": [
                "binary": binary.object,
                "mcp": mcp.object,
                "tool": tool.object,
                "registration": registration.object,
            ],
        ]
        return (code, object)
    }

    private static func assessTool(_ object: [String: Any]?, names: Set<String>, handshakeComplete: Bool) -> MCPDoctorToolLayer {
        guard handshakeComplete else {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "No focus_status result. The handshake did not finish.", hardFailure: true)
        }
        guard names.contains("focus_status") else {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "tools/list did not include focus_status.", hardFailure: true)
        }
        guard let object else {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "tools/call focus_status returned no result.", hardFailure: true)
        }
        if let error = object["error"] {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "focus_status failed: \(clip(String(describing: error), 240))", hardFailure: true)
        }
        guard let result = object["result"] as? [String: Any] else {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "focus_status returned no result object.", hardFailure: true)
        }
        let text = contentText(result)
        if jsonBool(result["isError"]) == true {
            return MCPDoctorToolLayer(status: "fail", name: "focus_status", active: nil,
                                       detail: "focus_status failed: \(clip(text.isEmpty ? "isError" : text, 240))", hardFailure: true)
        }
        let active = activeFlag(text)
        let detail: String
        if active == true {
            detail = "focus_status reported an existing focus session. The probe did not change it."
        } else if active == false {
            detail = "focus_status reported no selected window. The probe did not start focus."
        } else {
            detail = "focus_status completed. The probe did not start, switch, or stop focus."
        }
        return MCPDoctorToolLayer(status: "pass", name: "focus_status", active: active, detail: detail, hardFailure: false)
    }

    private static func contentText(_ result: [String: Any]) -> String {
        guard let content = result["content"] as? [Any] else { return "" }
        return content.compactMap { item -> String? in
            (item as? [String: Any])?["text"] as? String
        }.joined(separator: "\n")
    }

    private static func activeFlag(_ text: String) -> Bool? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return jsonBool(object["active"])
    }

    private enum ParsedBody {
        case failure(String)
        case parsed(Bool, String, String?, [String], String)
    }

    private static func configSource(_ file: MCPDoctorReadable, parser: (Data) -> ParsedBody) -> MCPDoctorSource {
        if let error = file.error {
            return MCPDoctorSource(id: file.id, path: file.path, present: file.present, registered: false, enabledState: "false",
                                    detail: error, command: nil, args: [], error: error)
        }
        guard file.present, let body = file.body else {
            return MCPDoctorSource(id: file.id, path: file.path, present: file.present, registered: false, enabledState: "false",
                                    detail: file.present ? "file is empty" : "file is absent", command: nil, args: [], error: nil)
        }
        switch parser(body) {
        case .failure(let error):
            return MCPDoctorSource(id: file.id, path: file.path, present: true, registered: false, enabledState: "false",
                                    detail: error, command: nil, args: [], error: error)
        case .parsed(let registered, let enabled, let command, let args, let detail):
            return MCPDoctorSource(id: file.id, path: file.path, present: true, registered: registered, enabledState: enabled,
                                    detail: detail, command: command, args: args, error: nil)
        }
    }

    private static func cacheLayerSource(_ cache: MCPDoctorCacheFact) -> MCPDoctorSource {
        var manifestStates: [String] = []
        var manifestErrors: [String] = []
        for manifest in cache.manifests {
            let parsed = parseRegistrationJSON(manifest.data)
            if let error = parsed.error { manifestErrors.append(manifest.relativePath + ": " + error) }
            if parsed.registered { manifestStates.append(parsed.enabledState) }
        }
        let pathHit = cache.relativePaths.contains(where: pathRegistersXYZLCU)
        let registered = !manifestStates.isEmpty || pathHit
        let enabledState: String
        if !manifestStates.isEmpty {
            enabledState = manifestStates.allSatisfy { $0 == "false" } ? "false" : "true"
        } else if pathHit {
            enabledState = "unknown"
        } else {
            enabledState = "false"
        }
        var parts: [String] = []
        if !cache.present { parts.append("directory is absent") }
        else if !registered { parts.append("xyzlcu is not listed") }
        else if enabledState == "unknown" { parts.append("cache path matches xyzlcu and no manifest enabled flag was found") }
        else { parts.append("manifest enabled=\(enabledState)") }
        if let note = cache.note, !note.isEmpty, !note.contains("stopped") { parts.append(note) }
        var error = cache.error
        if !manifestErrors.isEmpty {
            let joined = manifestErrors.joined(separator: "; ")
            error = error.map { $0 + " " + joined } ?? joined
        }
        if let note = cache.note, note.contains("stopped") {
            error = error.map { $0 + " " + note } ?? note
        }
        return MCPDoctorSource(id: "codex-plugins", path: cache.path, present: cache.present, registered: registered,
                                enabledState: enabledState, detail: parts.joined(separator: " "), command: nil, args: [], error: error)
    }

    private static func reduceMatches(_ matches: [(name: String, enabled: Bool?, explicit: Bool)]) -> (registered: Bool, enabledState: String, matchedName: String?) {
        guard !matches.isEmpty else { return (false, "false", nil) }
        let disabled = matches.allSatisfy { $0.explicit && $0.enabled == false }
        let name = matches.first { $0.name.compare("xyzlcu", options: [.caseInsensitive]) == .orderedSame }?.name ?? matches[0].name
        return (true, disabled ? "false" : "true", name)
    }

    private static func enabledField(_ dict: [String: Any]) -> (Bool?, Bool) {
        if let value = jsonBool(dict["enabled"]) { return (value, true) }
        if let text = dict["enabled"] as? String {
            if text == "true" { return (true, true) }
            if text == "false" { return (false, true) }
        }
        if let value = jsonBool(dict["disabled"]) { return (!value, true) }
        return (nil, false)
    }

    private static func serverName(_ keys: [String]) -> String? {
        guard keys.count >= 2, keys[0] == "mcp_servers" || keys[0] == "mcpServers" else { return nil }
        return namesXYZLCU(keys[1]) ? keys[1] : nil
    }

    private static func pluginName(_ keys: [String]) -> String? {
        guard keys.count >= 2, keys[0] == "plugins" else { return nil }
        return namesXYZLCU(keys[1]) ? keys[1] : nil
    }

    private static func stripComment(_ line: String) -> String {
        var out = ""
        var quote: Character?
        var escape = false
        for character in line {
            if let active = quote {
                out.append(character)
                if escape { escape = false; continue }
                if character == "\\" && active == "\"" { escape = true; continue }
                if character == active { quote = nil }
                continue
            }
            if character == "#" { break }
            if character == "\"" || character == "'" { quote = character }
            out.append(character)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isBareKey(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return (65...90).contains(value) || (97...122).contains(value) || (48...57).contains(value) || value == 95 || value == 45
    }

    private struct Scan {
        var value: String
        var next: String.Index
    }

    private static func scanString(_ text: String, at start: String.Index) -> Scan? {
        guard start < text.endIndex else { return nil }
        let quote = text[start]
        guard quote == "\"" || quote == "'" else { return nil }
        var index = text.index(after: start)
        var value = ""
        if quote == "'" {
            while index < text.endIndex {
                if text[index] == "'" { return Scan(value: value, next: text.index(after: index)) }
                value.append(text[index])
                index = text.index(after: index)
            }
            return nil
        }
        var escape = false
        while index < text.endIndex {
            let character = text[index]
            if escape {
                switch character {
                case "n": value.append("\n")
                case "t": value.append("\t")
                case "r": value.append("\r")
                case "\\", "\"", "/": value.append(character)
                default: value.append(character)
                }
                escape = false
            } else if character == "\\" {
                escape = true
            } else if character == "\"" {
                return Scan(value: value, next: text.index(after: index))
            } else {
                value.append(character)
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func parseTableKeys(_ inner: String) -> [String]? {
        var keys: [String] = []
        var index = inner.startIndex
        func skipSpace() {
            while index < inner.endIndex && (inner[index] == " " || inner[index] == "\t") { index = inner.index(after: index) }
        }
        while index < inner.endIndex {
            skipSpace()
            if index >= inner.endIndex { break }
            if inner[index] == "\"" || inner[index] == "'" {
                guard let parsed = scanString(inner, at: index) else { return nil }
                keys.append(parsed.value)
                index = parsed.next
            } else {
                let start = index
                while index < inner.endIndex && inner[index] != "." && inner[index] != " " && inner[index] != "\t" {
                    guard isBareKey(inner[index]) else { return nil }
                    index = inner.index(after: index)
                }
                if start == index { return nil }
                keys.append(String(inner[start..<index]))
            }
            skipSpace()
            if index < inner.endIndex && inner[index] == "." {
                index = inner.index(after: index)
                continue
            }
            if index < inner.endIndex { return nil }
        }
        return keys.isEmpty ? nil : keys
    }

    private static func splitAssignment(_ line: String) -> (key: String, value: String)? {
        var quote: Character?
        var escape = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if let active = quote {
                if escape { escape = false }
                else if character == "\\" && active == "\"" { escape = true }
                else if character == active { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == "=" {
                let key = String(line[..<index]).trimmingCharacters(in: .whitespacesAndNewlines)
                let value = String(line[line.index(after: index)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty else { return nil }
                return (key, value)
            }
            index = line.index(after: index)
        }
        return nil
    }

    private static func decodeCommand(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("\"") || trimmed.hasPrefix("'") {
            guard let parsed = scanString(trimmed, at: trimmed.startIndex), parsed.next == trimmed.endIndex else { return nil }
            return parsed.value
        }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/+-~:@")
        guard !trimmed.isEmpty, trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return trimmed
    }

    private static func parseStringArray(_ raw: String) -> [String]? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.first == "[", text.last == "]" else { return nil }
        var index = text.index(after: text.startIndex)
        let end = text.index(before: text.endIndex)
        var values: [String] = []
        while index < end {
            while index < end && (text[index] == " " || text[index] == "\t" || text[index] == "," || text[index] == "\n" || text[index] == "\r") {
                index = text.index(after: index)
            }
            if index >= end { break }
            guard text[index] == "\"" || text[index] == "'",
                  let parsed = scanString(text, at: index), parsed.next <= end else { return nil }
            values.append(parsed.value)
            index = parsed.next
        }
        return values
    }

    private static func jsonInt(_ value: Any?) -> Int? {
        guard let value else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
            return number.intValue
        }
        if let number = value as? Int { return number }
        return nil
    }

    private static func jsonBool(_ value: Any?) -> Bool? {
        guard let value else { return nil }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue }
            return nil
        }
        if let flag = value as? Bool { return flag }
        return nil
    }

    private static func clip(_ text: String, _ limit: Int) -> String {
        text.count <= limit ? text : String(text.prefix(limit))
    }
}

public enum MCPDoctorPaths {
    public static let activeRelative = ".xyzlcu-install/active/xyzlcu-core"

    public static func isActiveInstallPath(_ path: String) -> Bool {
        path.hasSuffix("/" + activeRelative)
    }

    /// Prefer the installer's stable active core when it sits beside the
    /// running binary. Do not search parent directories or the home folder.
    public static func preferredCore(runningPath: String, isExecutableFile: (String) -> Bool) -> (path: String, source: String) {
        guard runningPath.hasPrefix("/"), !runningPath.contains("\0") else { return ("", "unresolved") }
        if isActiveInstallPath(runningPath) { return (runningPath, "active-install") }
        let parent = parentDirectory(runningPath)
        let sibling = parent + "/" + activeRelative
        if sibling != runningPath && isExecutableFile(sibling) { return (sibling, "active-install") }
        return (runningPath, "running-process")
    }

    public static func resolveHome(override: String?, fallback: String) -> (path: String?, error: String?) {
        guard let override else {
            return fallback.hasPrefix("/") ? (fallback, nil) : (nil, "The home directory is not absolute.")
        }
        if override.hasPrefix("/"), override != "/", !override.utf8.contains(0), !override.contains("\n"), override.count < 4096 {
            return (override, nil)
        }
        return (nil, "XYZLCU_DOCTOR_HOME must be an absolute directory path.")
    }

    private static func parentDirectory(_ path: String) -> String {
        guard let slash = path.dropLast(path.hasSuffix("/") ? 1 : 0).lastIndex(of: "/") else { return "/" }
        let parent = path[..<slash]
        return parent.isEmpty ? "/" : String(parent)
    }
}

public struct MCPDoctorReadable: Equatable {
    public var id: String
    public var path: String
    public var present: Bool
    public var error: String?
    public var body: Data?
    public init(id: String, path: String, present: Bool, error: String? = nil, body: Data? = nil) {
        self.id = id
        self.path = path
        self.present = present
        self.error = error
        self.body = body
    }
}

public struct MCPDoctorManifest: Equatable {
    public var relativePath: String
    public var data: Data
    public init(relativePath: String, data: Data) {
        self.relativePath = relativePath
        self.data = data
    }
}

public struct MCPDoctorCacheFact: Equatable {
    public var path: String
    public var present: Bool
    public var error: String?
    public var relativePaths: [String]
    public var manifests: [MCPDoctorManifest]
    public var note: String?
    public init(path: String, present: Bool, error: String? = nil, relativePaths: [String] = [], manifests: [MCPDoctorManifest] = [], note: String? = nil) {
        self.path = path
        self.present = present
        self.error = error
        self.relativePaths = relativePaths
        self.manifests = manifests
        self.note = note
    }
}

public struct MCPDoctorCodexConfig: Equatable {
    public var registered: Bool
    public var enabledState: String
    public var matchedName: String?
    public var command: String?
    public var args: [String]
}

public struct MCPDoctorJSONMatch: Equatable {
    public var registered: Bool
    public var enabledState: String
    public var matchedName: String?
    public var error: String?
}

public struct MCPDoctorSource: Equatable {
    public var id: String
    public var path: String
    public var present: Bool
    public var registered: Bool
    public var enabledState: String
    public var detail: String
    public var command: String?
    public var args: [String]
    public var error: String?

    var object: [String: Any] {
        var result: [String: Any] = [
            "id": id,
            "path": path,
            "present": present,
            "registered": registered,
            "enabled": jsonEnabled(enabledState),
            "detail": detail,
        ]
        if let command { result["command"] = command }
        if !args.isEmpty { result["args"] = args }
        if let error { result["error"] = error }
        return result
    }
}

public struct MCPDoctorBinaryLayer: Equatable {
    public var status: String
    public var path: String
    public var source: String
    public var runningPath: String
    public var version: String?
    public var signing: String
    public var detail: String
    public var hardFailure: Bool

    var object: [String: Any] {
        [
            "status": status,
            "path": path,
            "source": source,
            "runningPath": runningPath,
            "version": version.map { $0 as Any } ?? NSNull(),
            "signing": signing,
            "detail": detail,
        ]
    }
}

public struct MCPDoctorMCPLayer: Equatable {
    public var status: String
    public var acceptedProtocolVersions: [String]
    public var toolCount: Int?
    public var ping: Bool
    public var serverName: String?
    public var serverVersion: String?
    public var usedDaemon: Bool
    public var timedOut: Bool
    public var childExit: Int32?
    public var detail: String
    public var hardFailure: Bool

    var object: [String: Any] {
        [
            "status": status,
            "acceptedProtocolVersions": acceptedProtocolVersions,
            "toolCount": toolCount.map { $0 as Any } ?? NSNull(),
            "ping": ping,
            "serverName": serverName.map { $0 as Any } ?? NSNull(),
            "serverVersion": serverVersion.map { $0 as Any } ?? NSNull(),
            "usedDaemon": usedDaemon,
            "timedOut": timedOut,
            "childExit": childExit.map { Int($0) as Any } ?? NSNull(),
            "detail": detail,
        ]
    }
}

public struct MCPDoctorToolLayer: Equatable {
    public var status: String
    public var name: String
    public var active: Bool?
    public var detail: String
    public var hardFailure: Bool

    var object: [String: Any] {
        [
            "status": status,
            "name": name,
            "active": active.map { $0 as Any } ?? NSNull(),
            "detail": detail,
        ]
    }
}

public struct MCPDoctorRegistrationLayer: Equatable {
    public var status: String
    public var registered: Bool
    public var enabledState: String
    public var detail: String
    public var sources: [MCPDoctorSource]

    var object: [String: Any] {
        [
            "status": status,
            "registered": registered,
            "enabled": jsonEnabled(enabledState),
            "sessionTypeDetected": false,
            "detail": detail,
            "hint": MCPDoctor.sessionHint,
            "sources": sources.map(\.object),
        ]
    }
}

private func jsonEnabled(_ state: String) -> Any {
    switch state {
    case "true": return true
    case "false": return false
    default: return NSNull()
    }
}
