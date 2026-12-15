import AppKit

extension Controller {
    @MainActor func offerSetup() {
        guard !smoke, !AXIsProcessTrusted(), !UserDefaults.standard.bool(forKey: "shownSetup") else { return }
        let alert = NSAlert()
        alert.messageText = NSLocalizedString("Switch apps with AltTabZen", comment: "")
        alert.informativeText = NSLocalizedString("setup.message", comment: "")
        alert.addButton(withTitle: NSLocalizedString("Open Accessibility settings", comment: ""))
        alert.addButton(withTitle: NSLocalizedString("Not now", comment: ""))
        NSApp.activate()
        let response = alert.runModal()
        UserDefaults.standard.set(true, forKey: "shownSetup")
        if response == .alertFirstButtonReturn { permissions() }
    }
}
