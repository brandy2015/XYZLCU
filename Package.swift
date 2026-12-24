// swift-tools-version:5.9
import PackageDescription

// 两个可执行文件：xyzlcu（C 写的轻量客户端，转发给守护进程）和 xyzlcu-core（主程序）。
// 发布用的 universal 版本请用 ./build.sh。
// Linux `swift test` builds IdentityProof only. Apple framework sources stay
// in the macOS package graph; GUI executables are omitted on Linux.
#if os(Linux)
let identityExclude = [
    "AXFallbackDisposition.swift",
    "AXOwnerPID.swift",
    "AXPressCapability.swift",
    "ScopedInputActivity.swift",
    "ProtectedPolicy.swift",
    "StrictJSON.swift",
    "AgentIPCFrameTransport.swift",
    "AgentIPCAdmission.swift",
    "AgentIPCPendingReceipt.swift",
    "PracticalCapture.swift",
    "ProofCoordinator.swift",
    "ProofSchema.swift",
    "DispatchAuthority.swift",
    "JSONSchemaValidator.swift",
]
let testExclude = [
    "AXFallbackDispositionTests.swift",
    "AXOwnerPIDTests.swift",
    "AXPressCapabilityTests.swift",
    "ScopedInputActivityTests.swift",
    "ProtectedPolicyTests.swift",
    "IdentityProofTests.swift",
    "AgentIPCFrameTransportTests.swift",
    "AgentIPCAdmissionTests.swift",
    "AgentIPCPendingReceiptTests.swift",
    "AuthorityTests.swift",
    "PracticalCaptureTests.swift",
    "ScopedFilePanelPolicyTests.swift",
]
#else
let identityExclude: [String] = []
let testExclude: [String] = []
#endif

var targets: [Target] = [
    .target(name: "IdentityProof", path: "Sources/IdentityProof", exclude: identityExclude),
    .testTarget(name: "IdentityProofTests", dependencies: ["IdentityProof"], path: "Tests/IdentityProofTests", exclude: testExclude),
]
#if os(macOS)
targets += [
    .executableTarget(
        name: "xyzlcu-core",
        dependencies: ["IdentityProof"],
        path: "Sources/xyzlcu",
        linkerSettings: [.linkedFramework("AppKit"), .linkedFramework("ApplicationServices"), .linkedFramework("ScreenCaptureKit"),
                         .linkedFramework("CoreMedia"), .linkedFramework("VideoToolbox"), .linkedFramework("Vision"),
                         .linkedLibrary("z")]
    ),
    .executableTarget(name: "xyzlcu", path: "Sources/client"),
]
#endif

let package = Package(
    name: "xyzlcu",
    platforms: [.macOS(.v13)],
    targets: targets
)
