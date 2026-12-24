import XCTest
@testable import IdentityProof

final class LiveBridgeProtocolTests: XCTestCase {
    func testOpenAIEncodersNeverEmbedSecrets() {
        let url = LiveBridgeProtocol.openaiURL(model: nil)
        XCTAssertTrue(url.contains("api.openai.com"))
        XCTAssertFalse(url.contains("sk-"))
        let session = LiveBridgeProtocol.openaiSessionUpdate(instructions: "Drive the Mac.")
        XCTAssertEqual(session["type"] as? String, "session.update")
        let image = LiveBridgeProtocol.openaiImageEvent(jpegBase64: "abc")
        XCTAssertEqual(image["type"] as? String, "conversation.item.create")
        let line = LiveBridgeProtocol.jsonLine(image)
        XCTAssertNotNil(line)
        XCTAssertTrue(line!.contains("input_image"))
        let audio = LiveBridgeProtocol.openaiAudioAppend(pcm16Base64: "qq==")
        XCTAssertEqual(audio["type"] as? String, "input_audio_buffer.append")
        XCTAssertEqual(LiveBridgeProtocol.openaiResponseCreate()["type"] as? String, "response.create")
        XCTAssertEqual(LiveBridgeProtocol.openaiTools().count, 6)
    }

    func testOpenAIFunctionCallDecodesCheckedClick() {
        let event: [String: Any] = [
            "type": "response.function_call_arguments.done",
            "name": "checked_click",
            "arguments": "{\"x\":12,\"y\":34,\"target\":\"Save\",\"role\":\"AXButton\"}",
        ]
        let actions = LiveBridgeProtocol.decodeActions(provider: .openai, object: event)
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(actions[0].kind, .checkedClick)
        XCTAssertEqual(actions[0].x, 12)
        XCTAssertEqual(actions[0].y, 34)
        XCTAssertEqual(actions[0].target, "Save")
        let argv = actions[0].argv(background: true)
        XCTAssertEqual(argv.first, "checked-click")
        XCTAssertTrue(argv.contains("--speed"))
        XCTAssertTrue(argv.contains("hyper"))
        XCTAssertTrue(argv.contains("--background"))
        XCTAssertTrue(argv.contains("--target"))
    }

    func testGeminiSetupAndToolCallDecode() {
        let setup = LiveBridgeProtocol.geminiSetup(model: "gemini-2.0-flash-live-001", instructions: "Look")
        let setupBody = setup["setup"] as? [String: Any]
        XCTAssertEqual(setupBody?["model"] as? String, "models/gemini-2.0-flash-live-001")
        XCTAssertTrue(LiveBridgeProtocol.geminiURL(model: nil).contains("BidiGenerateContent"))
        let image = LiveBridgeProtocol.geminiImageChunk(jpegBase64: "zz")
        XCTAssertNotNil(image["realtimeInput"])
        let audio = LiveBridgeProtocol.geminiAudioChunk(pcm16Base64: "aa")
        XCTAssertNotNil(audio["realtimeInput"])
        let event: [String: Any] = [
            "toolCall": [
                "functionCalls": [
                    ["name": "click", "args": ["x": 8, "y": 9, "target": "OK"]],
                    ["name": "type", "args": ["text": "hello"]],
                ],
            ],
        ]
        let actions = LiveBridgeProtocol.decodeGemini(event)
        XCTAssertEqual(actions.map(\.kind), [.click, .type])
        XCTAssertEqual(actions[1].text, "hello")
        XCTAssertEqual(actions[0].argv(background: false).prefix(3), ["click", "8", "9"])
    }

    func testNormalizedActionAndUnknownEvents() {
        let action = LiveBridgeProtocol.decodeNormalized(["action": "scroll", "dx": 0, "dy": -3])
        XCTAssertEqual(action?.kind, .scroll)
        XCTAssertEqual(action?.dy, -3)
        XCTAssertTrue(LiveBridgeProtocol.decodeOpenAI(["type": "session.updated"]).isEmpty)
        XCTAssertTrue(LiveBridgeProtocol.decodeGemini(["setupComplete": true]).isEmpty)
        let key = LiveDesktopAction(kind: .key, keys: ["cmd+s"])
        XCTAssertEqual(key.argv(background: false), ["key", "cmd+s", "--speed", "hyper"])
    }

    func testLiveSessionPolicyReadsEnvNamesWithoutSecrets() {
        XCTAssertEqual(LiveSessionPolicy.apiKeyVariable(for: .openai), "OPENAI_API_KEY")
        XCTAssertEqual(LiveSessionPolicy.apiKeyVariable(for: .gemini), "GEMINI_API_KEY")
        XCTAssertFalse(LiveSessionPolicy.hasAPIKey(provider: .openai, environment: [:]))
        XCTAssertTrue(LiveSessionPolicy.hasAPIKey(provider: .gemini, environment: ["GEMINI_API_KEY": "x"]))
        switch LiveSessionPolicy.parseProvider("GEMINI") {
        case .success(let provider): XCTAssertEqual(provider, .gemini)
        case .failure: XCTFail("gemini")
        }
        switch LiveSessionPolicy.parseProvider("claude") {
        case .failure(let error): XCTAssertEqual(error, .invalidProvider)
        case .success: XCTFail("unknown provider")
        }
        switch LiveSessionPolicy.parseDuration("3") {
        case .failure(let error): XCTAssertEqual(error, .invalidDuration)
        case .success: XCTFail("too short")
        }
        XCTAssertTrue(LiveSessionPolicy.durationExpired(startedAt: 0, now: 121, maxDurationSec: 120))
        XCTAssertTrue(LiveSessionPolicy.mouseAborted(startX: 0, startY: 0, currentX: 40, currentY: 0))
        XCTAssertFalse(LiveSessionPolicy.mouseAborted(startX: 0, startY: 0, currentX: 10, currentY: 0))
        XCTAssertTrue(LiveSessionPolicy.isSensitive(action: "click", text: "Delete"))
        XCTAssertEqual(LiveSessionPolicy.admitSensitive(action: "click", text: "Delete",
                                                        confirmSensitive: true, confirmed: false),
                       .sensitiveRefused)
        XCTAssertNil(LiveSessionPolicy.admitSensitive(action: "click", text: "Save",
                                                      confirmSensitive: true, confirmed: false))
        switch LiveSessionPolicy.parse(provider: "openai", fps: "5", quality: "0.6", duration: "60",
                                       confirmSensitive: true, audio: false, windowId: "9", app: "Notes") {
        case .success(let config):
            XCTAssertEqual(config.provider, .openai)
            XCTAssertEqual(config.windowId, 9)
            XCTAssertEqual(config.maxDurationSec, 60)
        case .failure(let error):
            XCTFail("valid live config \(error)")
        }
    }
}
