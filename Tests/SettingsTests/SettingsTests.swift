import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import AltTabModule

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
    func testPreviewUsesSymbolIfAppOrIconIsUnavailable() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".app")
        defer { try? FileManager.default.removeItem(at: app) }
        let symbol = "photo.fill"
        let fallback = Image(systemName: symbol)
        XCTAssertEqual(SwitcherSettings.previewIcon(in: app, fallback: symbol), fallback)

        let contents = app.appendingPathComponent("Contents")
        let resources = contents.appendingPathComponent("Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let info = ["CFBundleIconFile": "Test.icns", "CFBundleIdentifier": "test.preview"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        XCTAssertNotNil(Bundle(url: app))
        XCTAssertEqual(SwitcherSettings.previewIcon(in: app, fallback: symbol), fallback)
        try Data("Invalid icon".utf8).write(to: resources.appendingPathComponent("Test.icns"))
        XCTAssertEqual(SwitcherSettings.previewIcon(in: app, fallback: symbol), fallback)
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
            try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
        }
    }
}
