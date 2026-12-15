import SwiftUI
import XCTest
import ZenSnapshots
import ZenSystem
import ZenUI
@testable import AltTabZen

final class SettingsTests: XCTestCase {
    @MainActor
    func testSettingsInBothAppearances() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("References")
        let record = ProcessInfo.processInfo.environment["ZEN_RECORD_SNAPSHOTS"] == "1"
        let services = ZenServices(previewLogin: .on, trusted: true, updates: .automatic)
        let owner = Controller()
        for (tab, name) in [(ZenSection.primary, "switcher"), (.secondary, "filters"), (.system, "system")] {
            let view = SwitcherSettings(owner: owner, services: services, initial: tab)
            try ZenSnapshot.verify(view, name: name, directory: directory, record: record)
        }
    }
}
