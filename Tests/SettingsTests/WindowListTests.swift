import AppKit
import DeckCore
import XCTest
import ZenSnapshots
@testable import SwitchZenModule

// No live window enumeration, permission requests or activation.
private final class FixtureApp: NSRunningApplication {
    let id: pid_t
    let name: String
    let symbol: String

    init(_ id: pid_t, _ name: String, _ symbol: String) {
        self.id = id
        self.name = name
        self.symbol = symbol
        super.init()
    }

    override var processIdentifier: pid_t { id }
    override var localizedName: String? { name }
    override var bundleIdentifier: String? { "test." + name }
    override var isHidden: Bool { false }
    override var icon: NSImage? { NSImage(systemSymbolName: symbol, accessibilityDescription: name) }

    func row(_ title: String, minimized: Bool = false) -> Entry {
        Entry(app: self, window: AXUIElementCreateApplication(id), title: title, minimized: minimized)
    }
}

final class WindowListTests: XCTestCase {
    @MainActor private func fixture(mouseLocation: @escaping () -> NSPoint = { .zero }) -> Deck {
        let files = FixtureApp(101, "Files", "folder.fill")
        let browser = FixtureApp(102, "Browser", "safari.fill")
        let music = FixtureApp(103, "Music", "music.note")
        let otherBrowser = FixtureApp(104, "Browser", "safari.fill")
        let deck = Deck(mouseLocation: mouseLocation)
        deck.entries = [
            files.row("Documents"), browser.row("Drafts", minimized: true), browser.row("Project plan"),
            music.row("Playlists"), browser.row("Release checklist"), otherBrowser.row("Separate process"),
            browser.row("Meeting notes")
        ]
        deck.trusted = true
        deck.held = true
        deck.commandHeld = true
        deck.select(1)
        deck.displayFrame = CGRect(x: 0, y: 0, width: 1280, height: 800)
        deck.layout = StripLayout(count: deck.results.count, screenWidth: deck.displayFrame.width)
        return deck
    }

    @MainActor func testFilteredSingleWindowKeepsAppSelected() throws {
        let deck = fixture()
        let screen = CGRect(x: 1200, y: -200, width: 1024, height: 768)
        deck.filters.visibleSpacesOnly = true
        deck.filters.screen = screen
        for i in deck.entries.indices {
            deck.entries[i].onVisibleSpace = true
            deck.entries[i].bounds = screen
        }
        deck.entries[4].bounds = screen.offsetBy(dx: -screen.width, dy: 0)
        deck.entries[6].onVisibleSpace = false
        let app = try XCTUnwrap(deck.selected)
        XCTAssertEqual(deck.eligibleWindows(for: app).map(\.title), ["Project plan"])
        deck.moveVertical(1)
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.selected?.title, "Project plan")
        XCTAssertTrue(deck.commitFilters.groupApps)
    }

    @MainActor func testPointerKeepsKeyboardSelectionUntilItMovesAndCanReturnToStrip() throws {
        var pointer = NSPoint(x: 100, y: 200)
        let deck = fixture { pointer }
        let strip = try XCTUnwrap(deck.layout)
        deck.moveVertical(1)
        let layout = try XCTUnwrap(deck.windowList?.layout)
        let last = CGPoint(x: layout.listFrame.midX, y: WindowListLayout.inset + 10)
        deck.hover(at: last)
        XCTAssertEqual(deck.selected?.title, "Project plan")
        pointer.y += 1
        deck.hover(at: last)
        XCTAssertEqual(deck.selected?.title, "Meeting notes")
        XCTAssertEqual(deck.windowList?.anchor, 0)
        pointer.y += 1
        deck.hover(at: CGPoint(x: layout.listFrame.midX, y: layout.listFrame.maxY + 1))
        XCTAssertEqual(deck.selected?.title, "Meeting notes")
        pointer.y += 100
        deck.hover(at: CGPoint(x: layout.stripOrigin.x + strip.size.width / 2 - strip.tile - strip.gap,
                               y: layout.stripOrigin.y + strip.captionHeight + 10))
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.selected?.name, "Files")
    }

    @MainActor func testCustomWindowArrowChangesOnlyTheOpeningDirection() {
        let deck = fixture()
        deck.windowShortcut = .up
        deck.moveVertical(1)
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.index, 2)
        deck.select(1)
        deck.moveVertical(-1)
        XCTAssertEqual(deck.windowList?.index, 0)
        deck.moveVertical(1)
        XCTAssertEqual(deck.windowList?.index, 1)
        deck.moveVertical(-1)
        XCTAssertEqual(deck.windowList?.index, 0)
    }

    @MainActor func testDownOpensAtRepresentativeAndArrowsWrapInsideTheApp() {
        let deck = fixture()
        var frames: [CGRect] = []
        deck.resize = { frames.append($0) }
        XCTAssertEqual(deck.selected?.title, "Project plan")
        XCTAssertTrue(deck.commitFilters.groupApps)
        deck.moveVertical(1)
        XCTAssertEqual(deck.windowList?.rows.map(\.title), ["Project plan", "Release checklist", "Meeting notes"])
        XCTAssertEqual(deck.selected?.title, "Project plan")
        XCTAssertFalse(deck.commitFilters.groupApps)
        deck.moveVertical(-1)
        XCTAssertEqual(deck.selected?.title, "Meeting notes")
        deck.moveVertical(1)
        deck.moveVertical(1)
        XCTAssertEqual(deck.selected?.title, "Release checklist")
        XCTAssertEqual(deck.index, 1)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames.first, deck.windowList?.layout.panelFrame)
        deck.move(1)
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.selected?.name, "Music")
        XCTAssertTrue(deck.commitFilters.groupApps)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(frames.last, deck.layout?.centered(in: deck.displayFrame))
        deck.moveVertical(1)
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.selected?.name, "Music")
    }

    @MainActor func testWindowRulesAndDeferredMinimizedWindows() {
        let deck = fixture()
        let key = "test.Browser"
        var rule = AppRule(name: "Browser")
        rule.titleContains = "CHECK"
        deck.filters.rules[key] = rule
        deck.filters.hideMinimized = false
        deck.filters.minimizedLast = true
        deck.moveVertical(1)
        XCTAssertEqual(deck.windowList?.rows.map(\.title), ["Project plan", "Meeting notes", "Drafts"])
        deck.collapse()
        deck.filters.excluded[key] = "Browser"
        deck.select(0)
        deck.moveVertical(1)
        XCTAssertNil(deck.windowList)
        XCTAssertFalse(deck.results.contains { $0.appID == key })
    }

    @MainActor func testListDoesNotRedirectWhenExplicitChoiceBecomesIneligible() throws {
        let deck = fixture()
        deck.moveVertical(1)
        let selected = try XCTUnwrap(deck.selected)
        let sibling = try XCTUnwrap(deck.windowList?.rows.last)
        let removeSelection: (Entry) -> Entry? = {
            $0.title == selected.title ? nil : $0
        }
        XCTAssertNil(deck.commitFilters.focusTarget(selected, siblings: [sibling], query: "", trusted: true,
                                                     refresh: removeSelection))
        XCTAssertNil(deck.commitFilters.focusTarget(selected, siblings: [sibling], query: "", trusted: true) { entry in
            var live = entry
            live.minimized = entry.title == selected.title
            return live
        })
        XCTAssertNil(deck.commitFilters.focusTarget(selected, siblings: [sibling], query: "", trusted: false) { _ in
            XCTFail("Unexpected access after revocation")
            return nil
        })
        deck.collapse()
        let fallback = deck.commitFilters.focusTarget(selected, siblings: [sibling], query: "", trusted: true,
                                                       refresh: removeSelection)
        XCTAssertEqual(fallback?.title, sibling.title)
    }

    @MainActor func testSearchAlternateShortcutAndIndividualWindowsStillNavigateNormally() {
        for setup in [ { (deck: Deck) in deck.held = false },
                       { $0.commandHeld = false }, { $0.trusted = false }, { $0.filters.groupApps = false } ] {
            let deck = fixture()
            setup(deck)
            deck.moveVertical(1)
            XCTAssertNil(deck.windowList)
            XCTAssertEqual(deck.index, 2)
        }
        let deck = fixture()
        deck.moveVertical(1)
        deck.query = "meeting"
        XCTAssertNil(deck.windowList)
        XCTAssertEqual(deck.selected?.title, "Meeting notes")
    }

    @MainActor func testRenderWindowPicker() throws {
        _ = NSApplication.shared
        let deck = fixture()
        let layout = try XCTUnwrap(deck.layout)
        for expanded in [false, true] {
            if expanded {
                deck.moveVertical(1)
                deck.moveVertical(1)
                XCTAssertEqual(deck.windowList?.index, 1)
            }
            for dark in [false, true] {
                let png = try ZenSnapshot.render(Palette(deck: deck, layout: layout), dark: dark)
                let bitmap = try XCTUnwrap(NSBitmapImageRep(data: png))
                let size = deck.windowList?.layout.panelFrame.size ?? layout.size
                XCTAssertEqual(bitmap.pixelsWide, Int(size.width * 2))
                XCTAssertEqual(bitmap.pixelsHigh, Int(size.height * 2))
                if let path = ProcessInfo.processInfo.environment["ZEN_SNAPSHOT_OUTPUT"], !path.isEmpty {
                    let directory = URL(fileURLWithPath: path, isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let name = (expanded ? "windows" : "group") + (dark ? "-dark.png" : "-light.png")
                    try png.write(to: directory.appendingPathComponent(name))
                }
            }
        }
    }
}

extension WindowListTests {
    @MainActor func testLetterPickerAndHeldJumpRespectFilters() throws {
        _ = NSApplication.shared
        let deck = fixture()
        var rule = AppRule(name: "Browser")
        rule.letter = "B"
        deck.filters.rules["test.Browser"] = rule
        let picker = AppLetters.picker(for: "test.Browser", rules: deck.filters.rules)
        XCTAssertEqual(picker.selectedItem?.representedObject as? String, "B")
        let other = AppLetters.picker(for: "test.Files", rules: deck.filters.rules)
        XCTAssertNil(other.selectedItem?.representedObject)
        XCTAssertEqual(other.itemArray.first { $0.representedObject as? String == "B" }?.isEnabled, false)
        deck.select(0)
        XCTAssertFalse(deck.jump(to: "X"))
        XCTAssertTrue(deck.jump(to: "B"))
        let entry = try XCTUnwrap(deck.selected)
        XCTAssertEqual(entry.title, "Project plan")
        XCTAssertEqual(deck.shortcut(for: entry), "B")
        deck.moveVertical(1)
        XCTAssertTrue(deck.jump(to: "B"))
        XCTAssertNil(deck.windowList)
        deck.filters.rules["test.Browser"]?.letter = "M"
        XCTAssertEqual(deck.shortcut(for: entry), "⇧M")
        deck.commandHeld = false
        XCTAssertEqual(deck.shortcut(for: entry), "M")
        deck.select(0)
        deck.held = false
        XCTAssertNil(deck.shortcut(for: entry))
        XCTAssertFalse(deck.jump(to: "M"))
        deck.held = true
        deck.filters.excluded["test.Browser"] = "Browser"
        XCTAssertFalse(deck.jump(to: "M"))
        XCTAssertEqual(deck.index, 0)
    }

    @MainActor func testSearchRowsScrollHoverAndClear() throws {
        var pointer = NSPoint.zero
        let deck = fixture { pointer }
        deck.held = false
        let layout = StripLayout(count: 3, screenWidth: 1280, iconSize: IconSize(points: 72))
        deck.layout = layout
        deck.query = "Browser"
        XCTAssertTrue(deck.showsSearchRows)
        XCTAssertEqual(deck.results.count, 4)
        XCTAssertFalse(deck.commitFilters.groupApps)
        deck.moveVertical(-1)
        XCTAssertEqual(deck.index, 3)
        let range = layout.searchRange(count: deck.results.count, anchor: deck.anchor)
        XCTAssertTrue(range.contains(3))
        let point = CGPoint(x: 40, y: layout.size.height - 66)
        pointer.x += 12
        deck.hover(at: point)
        XCTAssertEqual(deck.index, range.lowerBound)
        XCTAssertEqual(deck.anchor, 3)
        XCTAssertNil(layout.searchHit(CGPoint(x: 35, y: layout.size.height - 10), visible: range))
        deck.query = "rc"
        XCTAssertEqual(deck.selected?.title, "Release checklist")
        deck.query = ""
        XCTAssertEqual(deck.results.count, 3)
        XCTAssertTrue(deck.commitFilters.groupApps)
        XCTAssertFalse(deck.showsSearchRows)
    }

    @MainActor func testDuplicateTitlesAndSearchRenders() throws {
        _ = NSApplication.shared
        let deck = fixture()
        let left = CGRect(x: -900, y: 0, width: 900, height: 800)
        let right = CGRect(x: 0, y: 0, width: 1200, height: 900)
        deck.displays = [WindowDisplay(name: "Studio", frame: left), WindowDisplay(name: "Built-in", frame: right)]
        deck.entries[2].title = "Project plan"
        deck.entries[4].title = "Project plan"
        deck.entries[2].bounds = left
        deck.entries[4].bounds = right
        let rows = deck.eligibleWindows(for: try XCTUnwrap(deck.selected))
        XCTAssertEqual(Entry.hints(for: rows, displays: deck.displays), [0: "Studio", 1: "Built-in"])
        XCTAssertEqual(Entry.hints(for: rows, displays: []), [0: "#1", 1: "#2"])
        let only = [WindowDisplay(name: "Built-in Retina Display", frame: right)]
        XCTAssertEqual(Entry.hints(for: rows, displays: only), [0: "#1", 1: "#2"])
        var same = rows
        same[1].bounds = left
        XCTAssertEqual(Entry.hints(for: same, displays: [deck.displays[0]]), [0: "#1", 1: "#2"])
        XCTAssertEqual(Entry.hints(for: same, displays: deck.displays), [0: "Studio #1", 1: "Studio #2"])
        XCTAssertTrue(Entry.hints(for: [rows[0], deck.entries[0]], displays: deck.displays).isEmpty)
        var rule = AppRule(name: "Browser")
        rule.letter = "B"
        deck.filters.rules["test.Browser"] = rule
        deck.moveVertical(1)
        for searching in [false, true] {
            if searching {
                deck.held = false
                deck.query = "pp"
                deck.layout = StripLayout(count: 3, screenWidth: 1280)
                XCTAssertEqual(deck.results.count, 2)
            }
            let layout = try XCTUnwrap(deck.layout)
            for dark in [false, true] {
                let png = try ZenSnapshot.render(Palette(deck: deck, layout: layout), dark: dark)
                let bitmap = try XCTUnwrap(NSBitmapImageRep(data: png))
                XCTAssertEqual(bitmap.pixelsHigh, Int((deck.windowList?.layout.panelFrame.height ?? layout.size.height) * 2))
                if let path = ProcessInfo.processInfo.environment["ZEN_SNAPSHOT_OUTPUT"], !path.isEmpty {
                    let directory = URL(fileURLWithPath: path, isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    let name = (searching ? "search" : "letters") + (dark ? "-dark.png" : "-light.png")
                    try png.write(to: directory.appendingPathComponent(name))
                }
            }
        }
    }
}

extension WindowListTests {
    @MainActor func testAlternateLettersOnlyApplyToEligibleAppsDuringOptionCycling() {
        let deck = fixture()
        var rule = AppRule(name: "Browser")
        rule.letter = "T"
        deck.filters.rules["test.Browser"] = rule
        XCTAssertTrue(deck.alternateLetters.isEmpty)
        deck.commandHeld = false
        XCTAssertEqual(deck.alternateLetters, ["T"])
        deck.filters.groupApps = false
        XCTAssertEqual(deck.alternateLetters, ["T"])
        deck.filters.excluded["test.Browser"] = "Browser"
        XCTAssertTrue(deck.alternateLetters.isEmpty)
        deck.filters.excluded.removeAll()
        deck.held = false
        XCTAssertTrue(deck.alternateLetters.isEmpty)
    }

    @MainActor func testAlternateBindingsKeepTabIDsSeparate() {
        XCTAssertTrue(AppLetters.alternateKeys(for: []).isEmpty)
        let bindings = AppLetters.alternateKeys(for: ["T", "J"])
        XCTAssertEqual(Set(bindings.values.map { $0.letter }), ["T", "J"])
        XCTAssertTrue(bindings.keys.allSatisfy { $0 > 2 })
    }

    @MainActor func testLetterEventsUseLayoutAndLeaveSearchAndMinimizeAlone() throws {
        func action(_ code: UInt16, _ input: String, flags: NSEvent.ModifierFlags = .command,
                    held: Bool = true, repeating: Bool = false) throws -> AppLetters.Action? {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: 0, context: nil, characters: input,
                charactersIgnoringModifiers: input, isARepeat: repeating, keyCode: code))
            return AppLetters.action(for: event, held: held)
        }
        XCTAssertEqual(try action(46, "m"), .minimize)
        XCTAssertEqual(try action(46, "M", flags: [.command, .shift]), .select("M"))
        XCTAssertEqual(try action(46, "m", flags: [.control, .option]), .select("M"))
        XCTAssertEqual(try action(46, "a"), .select("A"))
        XCTAssertEqual(try action(8, "\u{314A}"), .select("C"))
        XCTAssertNil(try action(8, "c", held: false))
        XCTAssertNil(try action(8, "c", flags: [], held: false))
        XCTAssertNil(try action(8, "c", repeating: true))
    }
}
