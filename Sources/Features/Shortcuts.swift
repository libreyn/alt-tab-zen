import AppKit
import Carbon.HIToolbox

enum AlternateShortcut: String, CaseIterable {
    case controlOption = "⌃⌥Tab"
    case option = "⌥Tab"
    case control = "⌃Tab"

    var modifiers: UInt32 {
        switch self {
        case .controlOption: UInt32(controlKey | optionKey)
        case .option: UInt32(optionKey)
        case .control: UInt32(controlKey)
        }
    }

    var releaseKey: NSEvent.ModifierFlags { self == .control ? .control : .option }

    // Keep the previous pair alive until both directions of the new shortcut are available.
    func register<Key>(_ bind: (UInt32, UInt32) -> Key?) -> [Key]? {
        guard let forward = bind(modifiers, 1),
              let backward = bind(modifiers | UInt32(shiftKey), 2) else { return nil }
        return [forward, backward]
    }
}

enum SearchShortcut: String, CaseIterable {
    case slash = "/"
    case semicolon = ";"
    case quote = "'"

    var code: UInt16 {
        switch self {
        case .slash: UInt16(kVK_ANSI_Slash)
        case .semicolon: UInt16(kVK_ANSI_Semicolon)
        case .quote: UInt16(kVK_ANSI_Quote)
        }
    }

    var name: String {
        switch self {
        case .slash: "slash"
        case .semicolon: "semicolon"
        case .quote: "apostrophe"
        }
    }
}

enum WindowShortcut: String, CaseIterable {
    case down = "↓"
    case up = "↑"

    var step: Int { self == .down ? 1 : -1 }
    var name: String { self == .down ? "Down Arrow" : "Up Arrow" }
}

// A nonactivating panel has no Edit menu to dispatch these key equivalents.
// Only target its own field editor. Held switcher letters belong to the deck.
@MainActor
enum SearchEditing {
    static func handle(_ event: NSEvent, in panel: NSPanel, held: Bool) -> Bool {
        guard !held, event.type == .keyDown, let editor = panel.firstResponder as? NSTextView,
              editor.isFieldEditor, editor.window === panel else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers == .command || modifiers == [.command, .shift] else { return false }
        let key = AppLetters.letter(for: event)
        if modifiers.contains(.shift) {
            guard key == "Z" else { return false }
            if let undo = editor.undoManager, undo.canRedo {
                undo.redo()
                editor.didChangeText()
            }
            return true
        }
        switch key {
        case "A": editor.selectAll(nil)
        case "C": editor.copy(nil)
        case "X": editor.cut(nil)
        case "V": editor.paste(nil)
        case "Z":
            // Undo updates the field editor but SwiftUI can otherwise retain the old query.
            if let undo = editor.undoManager, undo.canUndo {
                undo.undo()
                editor.didChangeText()
            }
        default: return false
        }
        return true
    }
}
