import ZenCompatibility
import AppKit

extension Controller {
    @MainActor func offerSetup() {
        guard !smoke, !ZenPermissions.live.isTrusted, !defaults.bool(forKey: "shownSetup") else { return }
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Switch apps with SwitchZen", comment: "")
        let name = ZenPermissions.accessibilityName()
        alert.informativeText = String(format: NSLocalizedString("setup.message", comment: ""), name, alternateShortcut.rawValue)
        alert.addButton(withTitle: NSLocalizedString("Open Settings…", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Not now", comment: ""))
        NSApp.activate()
        let response = alert.runModal()
        defaults.set(true, forKey: "shownSetup")
        if response == .alertFirstButtonReturn { permissions() }
    }
}
