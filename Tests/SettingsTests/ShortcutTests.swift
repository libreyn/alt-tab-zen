import AppKit
import Carbon.HIToolbox
import DeckCore
import SwiftUI
import XCTest
import ZenUI
@testable import SwitchZenModule

final class ShortcutTests: XCTestCase {
    @MainActor func testSearchSelectAllUsesOnlyTheFocusedEditor() throws {
        _ = NSApplication.shared
        let panel = ZenPanel()
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let deck = Deck()
        let layout = StripLayout(count: 0, screenWidth: 1280, showsSearchBar: true)
        let query = "Switch \u{D55C}\u{AE00} 👩‍💻"
        deck.query = query
        let host = NSHostingView(rootView: Palette(deck: deck, layout: layout))
        panel.setContentSize(host.fittingSize)
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        try focusSearchField(in: host, panel: panel)
        let editor = try XCTUnwrap(panel.firstResponder as? NSTextView)
        XCTAssertEqual(editor.string, deck.query)
        let wholeText = NSRange(location: 0, length: deck.query.utf16.count)
        for letter in ["a", "\u{3141}"] {
            let event = try key(letter, flags: .command)
            editor.setSelectedRange(NSRange(location: 1, length: 0))
            XCTAssertFalse(SearchEditing.handle(event, in: panel, held: true))
            XCTAssertEqual(editor.selectedRange().length, 0)
            XCTAssertTrue(SearchEditing.handle(event, in: panel, held: false))
            XCTAssertEqual(editor.selectedRange(), wholeText)
        }
        XCTAssertEqual(deck.query, editor.string)
        editor.undoManager?.beginUndoGrouping()
        editor.insertText("replacement", replacementRange: editor.selectedRange())
        editor.undoManager?.endUndoGrouping()
        XCTAssertEqual(editor.string, "replacement")
        XCTAssertEqual(deck.query, "replacement")
        XCTAssertTrue(SearchEditing.handle(try key("z", flags: .command), in: panel, held: false))
        XCTAssertEqual(deck.query, query)
        XCTAssertTrue(SearchEditing.handle(try key("Z", flags: [.command, .shift]), in: panel, held: false))
        XCTAssertEqual(deck.query, "replacement")
        for flags: NSEvent.ModifierFlags in [[], .option, [.command, .shift], [.command, .control]] {
            XCTAssertFalse(SearchEditing.handle(try key("a", flags: flags), in: panel, held: false))
        }
        panel.makeFirstResponder(nil)
        XCTAssertFalse(SearchEditing.handle(try key("a", flags: .command), in: panel, held: false))
    }

    @MainActor private func focusSearchField(in host: NSView, panel: NSPanel) throws {
        func find(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap(find).first
        }
        let field = try XCTUnwrap(find(host))
        XCTAssertTrue(panel.makeFirstResponder(field))
    }

    @MainActor private func key(_ text: String, flags: NSEvent.ModifierFlags) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: 0, windowNumber: 0, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(text.lowercased() == "z" ? kVK_ANSI_Z : kVK_ANSI_A)))
    }

    func testBothDirectionsMustRegisterAndReleaseTheCorrectModifier() {
        for shortcut in AlternateShortcut.allCases {
            let pair = shortcut.register { modifiers, id in (modifiers, id) }
            XCTAssertEqual(pair?.map { $0.1 }, [1, 2])
            XCTAssertEqual(pair?.map { $0.0 }, [shortcut.modifiers, shortcut.modifiers | UInt32(shiftKey)])
            XCTAssertEqual(shortcut.releaseKey, shortcut == .control ? .control : .option)
            for unavailable: UInt32 in [1, 2] {
                XCTAssertNil(shortcut.register { _, id in id == unavailable ? nil : id })
            }
        }
    }
}
