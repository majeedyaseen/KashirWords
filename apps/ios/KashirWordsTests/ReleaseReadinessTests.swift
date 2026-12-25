import XCTest
@testable import KashirWords

/// What must be true of the built app before a release (iOS M7).
@MainActor
final class ReleaseReadinessTests: XCTestCase {
    private func info(_ key: String) -> Any? { Bundle.main.object(forInfoDictionaryKey: key) }

    /// The palette is light only: in dark mode, text without its own colour was white on white.
    func testTheAppStaysInItsLightPalette() {
        XCTAssertEqual(info("UIUserInterfaceStyle") as? String, "Light")
    }

    func testThePrivacyManifestIsBundledAndMatchesTheApp() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((manifest["NSPrivacyTrackingDomains"] as? [String])?.count, 0)

        let collected = try XCTUnwrap(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertEqual(Set(collected.compactMap { $0["NSPrivacyCollectedDataType"] as? String }),
                       ["NSPrivacyCollectedDataTypeUserID", "NSPrivacyCollectedDataTypeGameplayContent"])
        for type in collected { XCTAssertEqual(type["NSPrivacyCollectedDataTypeTracking"] as? Bool, false) }

        let accessed = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let reasons = Dictionary(uniqueKeysWithValues: accessed.map {
            ($0["NSPrivacyAccessedAPIType"] as? String ?? "", $0["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? [])
        })
        XCTAssertEqual(reasons, ["NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"],
                                 "NSPrivacyAccessedAPICategoryFileTimestamp": ["C617.1"]])
    }

    /// Nothing in the app needs a permission, so it must not carry a permission text either.
    func testTheAppAsksForNoPermissions() {
        let texts = (Bundle.main.infoDictionary ?? [:]).keys.filter { $0.hasSuffix("UsageDescription") }
        XCTAssertEqual(texts, [])
    }
}
