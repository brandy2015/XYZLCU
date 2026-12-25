import Foundation
import XCTest
@testable import IdentityProof

final class UpdatePolicyTests: XCTestCase {
    func testSemanticVersionComparison() {
        XCTAssertLessThan(SemanticVersion(parsing: "1.1.2")!, SemanticVersion(parsing: "1.1.3")!)
        XCTAssertGreaterThan(SemanticVersion(parsing: "v1.2.0")!, SemanticVersion(parsing: "1.1.9")!)
        XCTAssertEqual(SemanticVersion(parsing: "v1.1.3")!, SemanticVersion(parsing: "1.1.3")!)
        XCTAssertLessThan(SemanticVersion(parsing: "1.1.3-rc.1")!, SemanticVersion(parsing: "1.1.3")!)
        XCTAssertLessThan(SemanticVersion(parsing: "1.1.3-rc.1")!, SemanticVersion(parsing: "1.1.3-rc.2")!)
        XCTAssertLessThan(SemanticVersion(parsing: "1.1.3-rc.2")!, SemanticVersion(parsing: "1.1.3-rc.10")!)
        XCTAssertNil(SemanticVersion(parsing: "not-a-version"))
        XCTAssertNil(SemanticVersion(parsing: "1.2"))
    }

    func testGitHubReleaseJSONParsing() {
        let json = """
        {
          "tag_name": "v1.1.3",
          "draft": false,
          "html_url": "https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3",
          "published_at": "2026-12-25T04:00:00Z",
          "body": "Update monitoring and one-click upgrade",
          "assets": [
            {
              "name": "xyzlcu-v1.1.3-macos-universal.zip",
              "browser_download_url": "https://github.com/brandy2015/XYZLCU/releases/download/v1.1.3/xyzlcu-v1.1.3-macos-universal.zip"
            },
            {
              "name": "SHA256SUMS",
              "browser_download_url": "https://github.com/brandy2015/XYZLCU/releases/download/v1.1.3/SHA256SUMS"
            }
          ]
        }
        """
        let result = GitHubReleaseInfo.parse(jsonData: Data(json.utf8))
        guard case .success(let info) = result else {
            return XCTFail("expected success, got \(result)")
        }
        XCTAssertEqual(info.version, "1.1.3")
        XCTAssertEqual(info.assetName, "xyzlcu-v1.1.3-macos-universal.zip")
        XCTAssertEqual(info.checksumsURL, "https://github.com/brandy2015/XYZLCU/releases/download/v1.1.3/SHA256SUMS")
        XCTAssertEqual(info.publishedAt, "2026-12-25T04:00:00Z")

        let evaluated = UpdateStatusRecord.evaluate(currentVersion: "1.1.2", release: info, checkedAt: "2026-12-25T04:05:00Z")
        XCTAssertTrue(evaluated.updateAvailable)
        XCTAssertEqual(evaluated.latestVersion, "1.1.3")

        let same = UpdateStatusRecord.evaluate(currentVersion: "1.1.3", release: info, checkedAt: "2026-12-25T04:05:00Z")
        XCTAssertFalse(same.updateAvailable)
    }

    func testGitHubReleaseRejectsDraftAndMissingArchive() {
        let draft = #"{"tag_name":"v1.1.3","draft":true,"assets":[]}"#
        XCTAssertEqual(GitHubReleaseInfo.parse(jsonData: Data(draft.utf8)), .failure(.draftRelease))

        let missingAsset = #"{"tag_name":"v1.1.3","draft":false,"assets":[{"name":"SHA256SUMS","browser_download_url":"https://example.com/SHA256SUMS"}]}"#
        XCTAssertEqual(
            GitHubReleaseInfo.parse(jsonData: Data(missingAsset.utf8)),
            .failure(.missingArchiveAsset("xyzlcu-v1.1.3-macos-universal.zip"))
        )
    }

    func testSHA256Verification() {
        let digest = "c20d0065412f6617264ed6d07d6fc515ed23ca3af419c75f01c02ee4d0acbdd8"
        let sums = "\(digest)  xyzlcu-v1.1.3-macos-universal.zip\n"
        XCTAssertEqual(
            UpdateVerification.verifySHA256(actualHex: digest.uppercased(), checksumsText: sums, assetName: "xyzlcu-v1.1.3-macos-universal.zip"),
            .success(digest)
        )
        let wrong = String(repeating: "0", count: 64)
        XCTAssertEqual(
            UpdateVerification.verifySHA256(actualHex: wrong, checksumsText: sums, assetName: "xyzlcu-v1.1.3-macos-universal.zip"),
            .failure(.checksumMismatch(expected: digest, actual: wrong))
        )
        XCTAssertEqual(
            UpdateVerification.verifySHA256(actualHex: digest, checksumsText: sums, assetName: "other.zip"),
            .failure(.missingChecksumEntry("other.zip"))
        )
    }

    func testCodesignDeveloperIDVerification() {
        let validDevID = """
        Executable=/tmp/xyzlcu
        Identifier=com.xyztech.xyzlcu.client
        CodeDirectory v=20500 size=512 flags=0x10000(runtime) hashes=12+2 location=embedded
        Authority=Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)
        Authority=Developer ID Certification Authority
        Authority=Apple Root CA
        TeamIdentifier=9GZYHL8TWB
        """
        let ok = UpdateVerification.verifyCodesignDetails(validDevID)
        guard case .success(let info) = ok else {
            return XCTFail("expected success, got \(ok)")
        }
        XCTAssertTrue(info.isDeveloperID)
        XCTAssertTrue(info.hasHardenedRuntime)
        XCTAssertEqual(info.teamIdentifier, "9GZYHL8TWB")

        let adHoc = """
        Executable=/tmp/xyzlcu
        Signature=adhoc
        TeamIdentifier=not set
        """
        guard case .failure(.adHocSignatureRejected) = UpdateVerification.verifyCodesignDetails(adHoc) else {
            return XCTFail("expected adHocSignatureRejected")
        }
        if case .failure(let err) = UpdateVerification.verifyCodesignDetails(adHoc, allowAdHoc: true) {
            XCTFail("expected allowAdHoc to pass, got \(err)")
        }

        let wrongTeam = """
        Authority=Developer ID Application: Someone Else (WRONGTEAM1)
        TeamIdentifier=WRONGTEAM1
        """
        XCTAssertEqual(
            UpdateVerification.verifyCodesignDetails(wrongTeam),
            .failure(.teamIDMismatch(expected: "9GZYHL8TWB", actual: "WRONGTEAM1"))
        )
    }

    func testUpdateStatusCacheRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("xyzlcu-update-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("update-status.json").path
        let record = UpdateStatusRecord(
            currentVersion: "1.1.2",
            latestVersion: "1.1.3",
            updateAvailable: true,
            releaseUrl: "https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3",
            assetName: "xyzlcu-v1.1.3-macos-universal.zip",
            assetUrl: "https://github.com/brandy2015/XYZLCU/releases/download/v1.1.3/xyzlcu-v1.1.3-macos-universal.zip",
            checksumsUrl: "https://github.com/brandy2015/XYZLCU/releases/download/v1.1.3/SHA256SUMS",
            publishedAt: "2026-12-25T04:00:00Z",
            notes: "Release notes",
            checkedAt: "2026-12-25T04:05:00Z",
            expectedTeamId: "9GZYHL8TWB",
            error: nil
        )
        try UpdateStatusRecord.writeCache(record, to: file)
        let loaded = UpdateStatusRecord.readCache(from: file)
        XCTAssertEqual(loaded, record)
        let reconciled = loaded?.reconciled(withCurrentVersion: "1.1.3")
        XCTAssertEqual(reconciled?.updateAvailable, false)
    }
}
