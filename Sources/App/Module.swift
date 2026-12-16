import Foundation
import ZenModule
import ZenSystem

@MainActor
public struct AltTabModule: ZenModule {
    public let id = "com.thezensuite.AltTabZen"
    public let name = "AltTabZen"
    public let legacyIDs = [BundleMigration.previous]

    public init() {}

    public func makeSession(in context: ZenModuleContext) -> any ZenSession {
        if context.standalone && Bundle.main.bundleIdentifier == id && !CommandLine.arguments.contains("--smoke") {
            BundleMigration.run()
            context.defaults.synchronize()
        }
        return Controller(context: context)
    }

    public static func runStandalone() {
        let services = CommandLine.arguments.contains("--smoke")
            ? ZenServices(previewLogin: .off, trusted: false, updates: .unavailable) : ZenServices()
        ZenApplication.run(AltTabModule(), services: services)
    }
}
