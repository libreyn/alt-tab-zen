import XCTest
import ZenModule
import ZenSystem
import SwitchZenModule
import AltTabModule

final class ModuleTests: XCTestCase {
    @MainActor func testInertRegistration() async throws {
        let module = SwitchZenModule()
        let services = ZenServices(previewLogin: .off, trusted: false, updates: .unavailable)
        let host = try ZenModuleHost(modules: [module], services: services)
        XCTAssertEqual(module.id, "com.thezensuite.AltTabZen")
        XCTAssertEqual(module.name, "SwitchZen")
        XCTAssertEqual(module.legacyIDs, ["io.github.chanjeon-dev.AltTabZen"])
        let legacy = AltTabModule()
        XCTAssertEqual(legacy.id, module.id)
        XCTAssertEqual(legacy.name, module.name)
        XCTAssertFalse(host.isEnabled(module.id))
        XCTAssertNil(host.settingsView(for: module.id))
        try await host.disable(module.id)
        await host.shutdown()
    }
}
