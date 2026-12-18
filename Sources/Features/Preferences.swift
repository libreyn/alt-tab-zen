import AppKit
import DeckCore

extension Controller {
    var iconSize: IconSize {
        IconSize(stored: defaults.string(forKey: "iconSize") ?? "automatic")
    }

    var showsSearchBar: Bool {
        !deck.held || (defaults.object(forKey: "alwaysShowSearchBar") as? Bool ?? true)
    }

    var appRules: [String: AppRule] {
        get {
            guard let data = defaults.data(forKey: "appRules") else { return [:] }
            return (try? JSONDecoder().decode([String: AppRule].self, from: data)) ?? [:]
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: "appRules")
                changed()
            }
        }
    }

    @objc func editRule(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        let empty = AppRule(name: sender.title)
        var rule = appRules[id] ?? empty
        let alert = NSAlert()
        alert.messageText = sender.title
        alert.informativeText = id
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        func check(_ label: String, _ value: Bool) -> NSButton {
            let box = NSButton(checkboxWithTitle: NSLocalizedString(label, comment: ""), target: nil, action: nil)
            box.state = value ? .on : .off
            stack.addArrangedSubview(box)
            return box
        }
        let windowless = check("Skip apps without windows", rule.skipWindowless)
        let fullscreen = check("Skip full-screen windows", rule.skipFullscreen)
        let pause = check("Pause shortcuts while active", rule.pauseShortcuts)
        let pauseFull = check("Pause shortcuts in full screen", rule.pauseFullscreen)
        stack.addArrangedSubview(NSTextField(labelWithString: NSLocalizedString("Skip windows whose title contains", comment: "")))
        let text = NSTextField(string: rule.titleContains)
        stack.addArrangedSubview(text)
        text.widthAnchor.constraint(equalToConstant: 320).isActive = true
        let reserved = Set([alternateShortcut, searchShortcut, windowShortcut].map(\.keyName))
        let picker = AppLetters.picker(for: id, rules: appRules, reserved: reserved)
        let shortcut = NSStackView(views: [NSTextField(labelWithString: "Switcher letter"), picker])
        shortcut.orientation = .horizontal
        stack.addArrangedSubview(shortcut)
        stack.setFrameSize(stack.fittingSize)
        alert.accessoryView = stack
        for label in ["Save", "Cancel", "Reset"] {
            alert.addButton(withTitle: NSLocalizedString(label, comment: ""))
        }
        NSApp.activate()
        alert.window.initialFirstResponder = text
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            rule.name = sender.title
            rule.letter = picker.selectedItem?.representedObject as? String
            rule.skipWindowless = windowless.state == .on
            rule.skipFullscreen = fullscreen.state == .on
            rule.pauseShortcuts = pause.state == .on
            rule.pauseFullscreen = pauseFull.state == .on
            rule.titleContains = text.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            appRules[id] = rule == empty ? nil : rule
        case .alertThirdButtonReturn: appRules[id] = nil
        default: break
        }
    }
}
