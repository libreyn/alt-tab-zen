import ZenUI
import UniformTypeIdentifiers
import SwiftUI
import DeckCore

struct WindowList {
    let rows: [Entry]
    let layout: WindowListLayout
    var index = 0
    var anchor = 0
}

final class Deck: ObservableObject {
    @Published var entries = [Entry]()
    @Published private(set) var index = 0
    @Published var query = "" { didSet { if oldValue != query { select(0) } } }
    @Published private(set) var windowList: WindowList?
    private(set) var anchor = 0
    private var pointer = NSPoint.zero
    private let mouseLocation: () -> NSPoint
    var layout: StripLayout?
    var displayFrame = CGRect.zero
    var displays: [WindowDisplay] = []
    var resize: (CGRect) -> Void = { _ in }

    init(mouseLocation: @escaping () -> NSPoint = { NSEvent.mouseLocation }) {
        self.mouseLocation = mouseLocation
    }

    // Only keyboard movement scrolls the strip. Hovering must keep the target under the pointer.
    func select(_ target: Int) {
        pointer = mouseLocation()
        anchor = target
        index = target
        collapse()
    }

    func hover(at point: NSPoint) {
        let position = mouseLocation()
        guard let layout, position != pointer else { return }
        pointer = position
        if showsSearchRows {
            let visible = layout.searchRange(count: results.count, anchor: anchor)
            if let target = layout.searchHit(point, visible: visible), index != target { index = target }
            return
        }
        var stripPoint = point
        if let list = windowList {
            let range = list.layout.visible(count: list.rows.count, anchor: list.anchor)
            if let row = list.layout.hitTest(point, visible: range) {
                if row != list.index { windowList?.index = row }
                return
            }
            stripPoint.x -= list.layout.stripOrigin.x
            stripPoint.y -= list.layout.stripOrigin.y
        }
        let visible = layout.visible(count: results.count, selected: anchor)
        if let target = layout.hitTest(stripPoint, visible: visible), target != index {
            index = target
            collapse()
        }
    }
    @Published var held = false
    @Published var trusted = false
    var commandHeld = false
    var cycleFlags: NSEvent.ModifierFlags = .command
    var searchShortcut: SwitcherKey = .slash
    var windowShortcut: SwitcherKey = .down
    var filters = Filters()
    var choose: (Entry) -> Void = { _ in }
    var permissions: () -> Void = {}
    var settings: () -> Void = {}
    var beginSearch: () -> Void = {}

    var results: [Entry] {
        filters.results(entries, query: query, trusted: trusted)
    }
    var showsSearchRows: Bool {
        !held && trusted && query.contains { !$0.isWhitespace }
    }
    private var selectedApp: Entry? {
        let rows = results
        return rows.indices.contains(index) ? rows[index] : nil
    }
    var selected: Entry? {
        if let list = windowList { return list.rows[list.index] }
        return selectedApp
    }

    var commitFilters: Filters {
        var effective = filters
        // Choosing a row, including the first row, pins an individual window.
        effective.groupApps = windowList == nil && filters.groupsResults(query: query, trusted: trusted)
        return effective
    }

    private var canExpand: Bool { held && commandHeld && trusted && filters.groupApps }

    func eligibleWindows(for app: Entry) -> [Entry] {
        guard canExpand, app.hasWindow else { return [] }
        var individual = filters
        individual.groupApps = false
        let siblings = entries.filter { $0.pid == app.pid && $0.hasWindow }
        return individual.results(siblings, query: query, trusted: trusted)
    }

    func matches(_ key: SwitcherKey, _ event: NSEvent) -> Bool {
        guard held, event.keyCode == key.code else { return false }
        if windowList != nil && (key.code == SwitcherKey.down.code || key.code == SwitcherKey.up.code) {
            return false
        }
        let flags = event.modifierFlags.intersection(SwitcherKey.supported)
        return flags.subtracting(cycleFlags.subtracting(key.flags)) == key.flags
    }

    func moveVertical(_ step: Int, allowExpansion: Bool = true) {
        if var list = windowList {
            pointer = mouseLocation()
            list.index = Selection.move(list.index, by: step, count: list.rows.count)
            list.anchor = list.index
            windowList = list
        } else if allowExpansion, windowShortcut == (step > 0 ? .down : .up) && canExpand {
            expandWindows()
        } else {
            move(step)
        }
    }

    func expandWindows() {
        guard canExpand, windowList == nil else { return }
        let apps = results
        guard let layout, apps.indices.contains(index) else { return }
        let rows = eligibleWindows(for: apps[index])
        guard rows.count > 1 else { return }
        let bounds = WindowListLayout(strip: layout, screen: displayFrame,
                                      visible: layout.visible(count: apps.count, selected: anchor),
                                      selected: index, count: rows.count)
        pointer = mouseLocation()
        windowList = WindowList(rows: rows, layout: bounds)
        resize(bounds.panelFrame)
    }

    func collapse() {
        guard windowList != nil else { return }
        windowList = nil
        if let layout { resize(layout.centered(in: displayFrame)) }
    }

    func move(_ step: Int) { select(Selection.move(index, by: step, count: results.count)) }
}

struct Palette: View {
    @ObservedObject var deck: Deck
    let layout: StripLayout
    @Environment(\.colorScheme) private var scheme
    @FocusState private var editing: Bool

    private func tile(_ entry: Entry, index: Int, label: String, shortcut: String?) -> some View {
        let selected = deck.index == index
        let side = layout.tile
        let shape = RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
        return Button {
            deck.collapse()
            deck.choose(entry)
        } label: {
            Image(nsImage: entry.app.icon ?? NSWorkspace.shared.icon(for: .applicationBundle))
                .resizable().interpolation(.high).scaledToFit()
                .frame(width: side * 0.91, height: side * 0.91)
                .opacity(entry.hidden ? 0.55 : 1)
                .frame(width: side, height: side)
                .background(shape.fill(Color.primary.opacity(selected ? (scheme == .dark ? 0.23 : 0.14) : 0)))
                .overlay(shape.strokeBorder(Color.primary.opacity(selected ? 0.14 : 0)))
                .overlay(alignment: .topTrailing) {
                    if let shortcut {
                        Text(shortcut).font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 21)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.18)))
                            .padding(4)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if entry.minimized {
                        Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.72)).padding(6)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .accessibilityLabel(label + (shortcut.map { ", " + $0 } ?? ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        if let list = deck.windowList {
            let bounds = list.layout
            ZStack(alignment: .bottomLeading) {
                strip.padding(.leading, bounds.stripOrigin.x).padding(.bottom, bounds.stripOrigin.y)
                WindowRows(list: list, displays: deck.displays, choose: deck.choose)
                    .padding(.leading, bounds.listFrame.minX)
            }
            .frame(width: bounds.panelFrame.width, height: bounds.panelFrame.height, alignment: .bottomLeading)
        } else {
            strip
        }
    }

    private func searchHeader(count: Int) -> some View {
        let title = deck.trusted ? "Search apps and windows" : "Search apps"
        return HStack(spacing: 10) {
            if deck.held {
                // A button leaves keyboard focus with the switcher until search is requested.
                Button(action: deck.beginSearch) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                        Text(title).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(deck.searchShortcut.label).font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 4).frame(minWidth: 21, minHeight: 21)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(0.35)))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(false)
                .accessibilityLabel(title).accessibilityHint("Press \(deck.searchShortcut.name) to search")
            } else {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(title, text: $deck.query)
                    .textFieldStyle(.plain).focused($editing).onAppear { editing = true }
                if !deck.trusted {
                    Button("Permissions", action: deck.permissions).buttonStyle(.plain)
                }
                if deck.showsSearchRows && count > layout.searchSlots {
                    WindowCount(count: count, selection: deck.index)
                }
            }
            ZenSettingsButton(action: deck.settings)
        }
        .font(.system(size: 16)).padding(.horizontal, 22).frame(height: StripLayout.searchHeader - 1)
    }

    private var strip: some View {
        let rows = deck.results
        let visible = layout.visible(count: rows.count, selected: deck.anchor)
        let showTitles = deck.trusted && !deck.filters.groupApps && !deck.showsSearchRows
        let hints = showTitles ? Entry.hints(for: rows, displays: deck.displays) : [:]
        func caption(_ index: Int) -> String {
            let entry = rows[index]
            let title = showTitles && !entry.title.isEmpty ? " — " + entry.title : ""
            return entry.name + title + (hints[index].map { " · " + $0 } ?? "")
        }
        return VStack(spacing: 0) {
            if layout.showsSearchBar {
                searchHeader(count: rows.count)
                Divider().frame(height: 1)
            }
            if rows.isEmpty {
                Text(deck.query.isEmpty ? NSLocalizedString("No apps to switch to", comment: "") : NSLocalizedString("No matches", comment: ""))
                    .frame(maxHeight: .infinity)
            } else if deck.showsSearchRows {
                let range = layout.searchRange(count: rows.count, anchor: deck.anchor)
                ResultRows(rows: rows, visible: range, selected: deck.index, displays: deck.displays,
                           searching: true, choose: deck.choose)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                HStack(spacing: layout.gap) {
                    ForEach(visible, id: \.self) { index in
                        let entry = rows[index]
                        tile(entry, index: index, label: caption(index), shortcut: deck.shortcut(for: entry))
                    }
                }
                .padding(.top, layout.topInset)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    if visible.lowerBound > 0 { Image(systemName: "chevron.left").padding(.leading, 4) }
                }
                .overlay(alignment: .trailing) {
                    if visible.upperBound < rows.count { Image(systemName: "chevron.right").padding(.trailing, 4) }
                }
                HStack(spacing: 8) {
                    if rows.indices.contains(deck.index) {
                        let app = rows[deck.index]
                        Text(caption(deck.index))
                            .font(.system(size: 16, weight: .medium))
                            .lineLimit(1).truncationMode(.middle)
                        let count = deck.windowList?.rows.count ?? deck.eligibleWindows(for: app).count
                        if count > 1 {
                            WindowCount(count: count, selection: deck.windowList?.index, shortcut: deck.windowShortcut)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: layout.captionHeight).offset(y: -2)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .zenPanelStyle()
    }
}
