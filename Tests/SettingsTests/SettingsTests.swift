import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import AltTabZen

// A named suite still sees the test process's argument domain. Let @AppStorage
// use its declared defaults without reading or writing the host's preferences.
private final class SnapshotDefaults: UserDefaults {
    override func object(forKey defaultName: String) -> Any? { nil }
    override func set(_ value: Any?, forKey defaultName: String) {
        XCTFail("Rendering settings must not change \(defaultName)")
    }
}

final class SettingsTests: XCTestCase {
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
        let owner = Controller()
        for (tab, name) in [(ZenSection.primary, "switcher"), (.secondary, "filters"), (.system, "system")] {
            let view = SwitcherSettings(owner: owner, services: services, initial: tab)
                .defaultAppStorage(preferences)
            try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
        }
    }
}
