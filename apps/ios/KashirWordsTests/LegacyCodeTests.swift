import UIKit
import XCTest
@testable import KashirWords

/// The UIKit app that shipped before the SwiftUI rework lives in `KashirWords/Legacy/`.
/// Those files are kept in the repository (CLAUDE.md: never delete without proof) but are no
/// longer compiled or bundled. These tests prove the running app does not depend on them.
final class LegacyCodeTests: XCTestCase {

    func testAppDoesNotLaunchThroughUIKitStoryboardsOrDelegates() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertNil(info["UIMainStoryboardFile"], "The SwiftUI App is the entry point; no main storyboard")
        XCTAssertNil(info["UIApplicationSceneManifest"], "No UIKit scene delegate is configured")
        XCTAssertEqual(info["UILaunchStoryboardName"] as? String, "LaunchScreen")
    }

    func testLegacyUIKitTypesAreNotCompiledIntoTheApp() {
        for name in ["AppDelegate", "SceneDelegate", "MainViewController", "SettingsViewController",
                     "CategoryListItem", "categoryElementsCell", "categoryItemCellCollectionViewCell",
                     "DesignableView"] {
            XCTAssertNil(NSClassFromString("KashirWords.\(name)"), "\(name) should not be in the build")
        }
    }

    func testLegacyInterfaceFilesAreNotBundled() {
        let bundle = Bundle.main
        XCTAssertNil(bundle.url(forResource: "Main", withExtension: "storyboardc"))
        XCTAssertNil(bundle.url(forResource: "categoryElementsCell", withExtension: "nib"))
        XCTAssertNil(bundle.url(forResource: "categoryItemCellCollectionViewCell", withExtension: "nib"))
        XCTAssertNotNil(bundle.url(forResource: "LaunchScreen", withExtension: "storyboardc"))
    }

    func testNewBrandArtworkReplacesTheOld() {
        XCTAssertEqual(Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String, "Kashir Words")
        // The launch storyboard names these; a missing one would show as an empty launch screen.
        XCTAssertNotNil(UIImage(named: "LaunchTitle"))
        XCTAssertNotNil(UIImage(named: "LaunchRidges"))
        XCTAssertNotNil(UIColor(named: "LaunchSky"))
        // Kept in KashirWords/Legacy/Artwork, not shipped.
        XCTAssertNil(UIImage(named: "LaunchScreen"))
    }
}
