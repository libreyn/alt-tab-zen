import Foundation
import ZenModule
import ZenSystem

@MainActor
public struct SwitchZenModule: ZenModule {
    public let id = BundleMigration.current
    public let name = "SwitchZen"
    public let legacyIDs = [BundleMigration.priorRelease, BundleMigration.previous]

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
        ZenApplication.run(SwitchZenModule(), services: services)
    }
}
