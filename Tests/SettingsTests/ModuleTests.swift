import XCTest
import ZenModule
import ZenSystem
import SwitchZenModule

final class ModuleTests: XCTestCase {
    @MainActor func testInertRegistration() async throws {
        let module = SwitchZenModule()
        let services = ZenServices(previewLogin: .off, trusted: false, updates: .unavailable)
        let host = try ZenModuleHost(modules: [module], services: services)
        XCTAssertEqual(module.id, "com.thezensuite.SwitchZen")
        XCTAssertEqual(module.name, "SwitchZen")
        XCTAssertEqual(module.legacyIDs, ["com.thezensuite.AltTabZen", "io.github.chanjeon-dev.AltTabZen"])
        XCTAssertFalse(host.isEnabled(module.id))
        XCTAssertNil(host.settingsView(for: module.id))
        try await host.disable(module.id)
        await host.shutdown()
    }
}
