import XCTest
import ZenModule
import ZenSystem
import AltTabModule

final class ModuleTests: XCTestCase {
    @MainActor func testInertRegistration() async throws {
        let module = AltTabModule()
        let services = ZenServices(previewLogin: .off, trusted: false, updates: .unavailable)
        let host = try ZenModuleHost(modules: [module], services: services)
        XCTAssertEqual(module.id, "com.thezensuite.AltTabZen")
        XCTAssertEqual(module.name, "AltTabZen")
        XCTAssertFalse(host.isEnabled(module.id))
        XCTAssertNil(host.settingsView(for: module.id))
        try await host.disable(module.id)
        await host.shutdown()
    }
}
