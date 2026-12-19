import Foundation
import ZenModule
import ZenSystem

@MainActor
public struct SwitchZenModule: ZenModule {
    public let id = "com.thezensuite.SwitchZen"
    public let name = "SwitchZen"

    public init() {}

    public func makeSession(in context: ZenModuleContext) -> any ZenSession {
        Controller(context: context)
    }

    public static func runStandalone() {
        let services = CommandLine.arguments.contains("--smoke")
            ? ZenServices(previewLogin: .off, trusted: false, updates: .unavailable) : ZenServices()
        ZenApplication.run(SwitchZenModule(), services: services)
    }
}
