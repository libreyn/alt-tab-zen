import AppKit
import DeckCore

enum AppLetters {
    static let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init)

    // The menu disables a letter in use instead of silently taking it away.
    static func picker(for id: String, rules: [String: AppRule], reserved: Set<String> = []) -> NSPopUpButton {
        let popup = NSPopUpButton()
        popup.autoenablesItems = false
        popup.addItem(withTitle: "None")
        for letter in alphabet {
            let other = rules.first { $0.key != id && $0.value.letter == letter }
            let label = letter == "M" ? "M (Shift-M during ⌘Tab)" : letter
            let owner = reserved.contains(letter) ? "Switcher shortcut" : other?.value.name
            popup.addItem(withTitle: label + (owner.map { " — " + $0 } ?? ""))
            popup.lastItem?.representedObject = letter
            popup.lastItem?.isEnabled = owner == nil
            if rules[id]?.letter == letter { popup.selectItem(at: popup.numberOfItems - 1) }
        }
        popup.setAccessibilityLabel("Switcher letter")
        return popup
    }

    enum Action: Equatable {
        case minimize
        case select(String)
    }

    static func action(for event: NSEvent, held: Bool) -> Action? {
        guard held || event.modifierFlags.contains(.command) else { return nil }
        let letter = letter(for: event)
        if event.modifierFlags.contains(.command), !event.modifierFlags.contains(.shift), letter == "M" {
            return .minimize
        }
        guard held, !event.isARepeat, let letter else { return nil }
        return .select(letter)
    }

    // Prefer the active Latin layout. For non-Latin input sources use the
    // physical ANSI letter position, without changing the user's input source.
    static func letter(for event: NSEvent) -> String? {
        if let text = event.charactersIgnoringModifiers?.uppercased(), alphabet.contains(text) {
            return text
        }
        return ansi[event.keyCode]
    }

    // Resolve the current layout without posting an event. Shortcut IDs 1 and 2
    // are reserved for the two directions of the alternate shortcut.
    static func alternateKeys(for letters: Set<String>) -> [UInt32: (code: Int, letter: String)] {
        guard !letters.isEmpty else { return [:] }
        var bindings = [UInt32: (code: Int, letter: String)]()
        for code in ansi.keys {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { continue }
            event.flags = []
            guard let key = NSEvent(cgEvent: event), let value = letter(for: key), letters.contains(value)
            else { continue }
            bindings[UInt32(code) + 3] = (Int(code), value)
        }
        return bindings
    }

    private static let ansi: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U",
        34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M"
    ]
}

extension Deck {
    var alternateLetters: Set<String> {
        guard held, !commandHeld, filters.rules.values.contains(where: { $0.letter != nil }) else { return [] }
        return Set(results.compactMap { filters.rules[$0.appID]?.letter })
    }

    func shortcut(for entry: Entry) -> String? {
        guard held, let letter = filters.rules[entry.appID]?.letter else { return nil }
        return commandHeld && letter == "M" ? "⇧M" : letter
    }

    @discardableResult
    func jump(to letter: String) -> Bool {
        guard held, let target = results.firstIndex(where: { filters.rules[$0.appID]?.letter == letter })
        else { return false }
        select(target)
        return true
    }
}
