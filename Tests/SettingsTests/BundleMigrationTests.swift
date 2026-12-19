import XCTest
@testable import SwitchZenModule

final class BundleMigrationTests: XCTestCase {
    func testImportIsScopedAndDoesNotUndoUserChanges() throws {
        let source = UUID().uuidString
        let target = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: target))
        defer {
            defaults.removePersistentDomain(forName: source)
            defaults.removePersistentDomain(forName: target)
        }
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertNil(defaults.object(forKey: "groupApps"))
        defaults.setPersistentDomain(["alternateShortcut": "custom", "alwaysShowSearchBar": false,
                                      "searchShortcut": "slash", "windowShortcut": "down",
                                      "groupApps": true, "currentScreen": true, "unrelated": "skip",
                                      "excludedApps": ["io.github.chanjeon-dev.BarZen": "BarZen"],
                                      "SUEnableAutomaticChecks": false], forName: source)
        defaults.set(false, forKey: "currentScreen")
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertEqual(defaults.string(forKey: "alternateShortcut"), "custom")
        XCTAssertEqual(defaults.string(forKey: "searchShortcut"), "slash")
        XCTAssertEqual(defaults.string(forKey: "windowShortcut"), "down")
        XCTAssertEqual(defaults.object(forKey: "alwaysShowSearchBar") as? Bool, false)
        XCTAssertTrue(defaults.bool(forKey: "groupApps"))
        XCTAssertFalse(defaults.bool(forKey: "currentScreen"))
        XCTAssertEqual(defaults.object(forKey: "SUEnableAutomaticChecks") as? Bool, false)
        let excluded = defaults.dictionary(forKey: "excludedApps")
        XCTAssertEqual(excluded?["com.thezensuite.BarZen"] as? String, "BarZen")
        XCTAssertEqual(excluded?["io.github.chanjeon-dev.BarZen"] as? String, "BarZen")
        XCTAssertNil(defaults.object(forKey: "unrelated"))
        defaults.removeObject(forKey: "groupApps")
        BundleMigration.run(defaults: defaults, source: source, target: target)
        XCTAssertNil(defaults.object(forKey: "groupApps"))
        XCTAssertEqual(defaults.persistentDomain(forName: source)?["groupApps"] as? Bool, true)
    }
}
