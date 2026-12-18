import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import SwitchZenModule

// A named suite still sees the test process's argument domain. Let @AppStorage
// use its declared defaults without reading or writing the host's preferences.
private final class SnapshotDefaults: UserDefaults {
    override func object(forKey defaultName: String) -> Any? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {
        XCTFail("Rendering settings must not change \(defaultName)")
    }
}

final class SettingsTests: XCTestCase {
    @MainActor func testSearchPreferenceOnlyHidesTheBarDuringCycling() throws {
        _ = NSApplication.shared
        let name = "test.switcher." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let services = ZenServices(previewLogin: .off, trusted: true, updates: .unavailable)
        let owner = Controller(preview: services, defaults: store)
        owner.deck.held = true
        XCTAssertTrue(owner.showsSearchBar)
        store.set(false, forKey: "alwaysShowSearchBar")
        XCTAssertFalse(owner.showsSearchBar)
        owner.deck.held = false
        XCTAssertTrue(owner.showsSearchBar)
        store.set("small", forKey: "iconSize")
        XCTAssertEqual(owner.iconSize.points, 72)
        store.set("103", forKey: "iconSize")
        let next = Controller(preview: services, defaults: store)
        next.deck.held = true
        XCTAssertFalse(next.showsSearchBar)
        XCTAssertEqual(next.iconSize.points, 103)
        store.set("automatic", forKey: "iconSize")
        XCTAssertNil(next.iconSize.points)
    }

    @MainActor func testCommandTabFallsBackWhenPausedDisabledOrUntrusted() {
        XCTAssertTrue(Controller.shouldInterceptCommandTab(paused: false, trusted: true, enabled: true))
        XCTAssertFalse(Controller.shouldInterceptCommandTab(paused: false, trusted: false, enabled: true))
        XCTAssertFalse(Controller.shouldInterceptCommandTab(paused: true, trusted: true, enabled: true))
        XCTAssertFalse(Controller.shouldInterceptCommandTab(paused: false, trusted: true, enabled: false))
    }

    @MainActor
    func testSettingsInBothAppearances() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("References")
        let record = ProcessInfo.processInfo.environment["ZEN_RECORD_SNAPSHOTS"] == "1"
        let services = ZenServices(previewLogin: .on, trusted: true, updates: .automatic)
        let preferences = SnapshotDefaults()
        let owner = Controller(preview: services)
        for (tab, name) in [(ZenSection.primary, "switcher"), (.secondary, "filters"), (.system, "system")] {
            let view = SwitcherSettings(owner: owner, services: services, initial: tab)
                .defaultAppStorage(preferences)
            do {
                try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
            } catch {
                // Keep both appearances for review even if the first comparison failed.
                if let path = ProcessInfo.processInfo.environment["ZEN_SNAPSHOT_OUTPUT"], !path.isEmpty {
                    let output = URL(fileURLWithPath: path, isDirectory: true)
                    for dark in [false, true] {
                        let file = output.appendingPathComponent(name + (dark ? "-dark.png" : "-light.png"))
                        try ZenSnapshot.render(view, dark: dark).write(to: file)
                    }
                }
                XCTFail("\(name) settings: \(error)")
            }
        }
    }
}
