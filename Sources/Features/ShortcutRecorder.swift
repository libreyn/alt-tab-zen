import AppKit
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let owner: Controller
    let slot: ShortcutSlot
    let key: SwitcherKey
    let commit: (SwitcherKey) -> Void

    func makeNSView(context: Context) -> RecordButton {
        let button = RecordButton()
        button.owner = owner
        button.slot = slot
        button.target = button
        button.action = #selector(RecordButton.begin)
        button.bezelStyle = .rounded
        button.setAccessibilityLabel(slot.rawValue)
        button.toolTip = "Click to record a shortcut. Press Escape to cancel."
        return button
    }

    func updateNSView(_ button: RecordButton, context: Context) {
        button.commit = commit
        button.value = key.label
    }

    static func dismantleNSView(_ button: RecordButton, coordinator: ()) { button.cancel() }
}

@MainActor
final class RecordButton: NSButton {
    weak var owner: Controller?
    var slot: ShortcutSlot = .alternate
    var commit: (SwitcherKey) -> Void = { _ in }
    var value = "" { didSet { if monitor == nil { title = value } } }
    private var monitor: Any?

    @objc func begin() {
        guard monitor == nil else { cancel(); return }
        guard let window, let owner else { return }
        owner.recorder?.cancel()
        owner.recorder = self
        title = slot == .alternate ? "Press shortcut…" : "Press key…"
        NotificationCenter.default.addObserver(self, selector: #selector(cancel),
                                                name: NSWindow.didResignKeyNotification, object: window)
        // Listen only while this control is armed, and only in the settings window.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) {
            [weak self] event in
            guard let self else { return event }
            if event.type == .leftMouseDown, event.window === self.window,
               self.bounds.contains(self.convert(event.locationInWindow, from: nil)) {
                self.cancel()
                return nil
            }
            guard event.type == .keyDown, let window = self.window, window.isKeyWindow,
                  event.window == nil || event.window === window else {
                self.cancel()
                return event
            }
            self.record(event)
            return nil
        }
    }

    func record(_ event: NSEvent) {
        guard monitor != nil, !event.isARepeat else { return }
        cancel()
        if event.keyCode != 53 { commit(slot.capture(event)) }
    }

    @objc func cancel() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        if owner?.recorder === self { owner?.recorder = nil }
        title = value
    }
}
