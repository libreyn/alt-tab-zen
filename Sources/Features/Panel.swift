import ZenUI
import UniformTypeIdentifiers
import SwiftUI
import DeckCore

final class Deck: ObservableObject {
    @Published var entries = [Entry]()
    @Published var index = 0
    @Published var query = "" { didSet { if oldValue != query { select(0) } } }
    private(set) var anchor = 0
    private var pointer = NSPoint.zero
    var layout: StripLayout?

    // Only keyboard movement scrolls the strip. Hovering must keep the target under the pointer.
    func select(_ target: Int) {
        pointer = NSEvent.mouseLocation
        anchor = target
        index = target
    }

    func hover(at point: NSPoint) {
        guard let layout, NSEvent.mouseLocation != pointer else { return }
        pointer = NSEvent.mouseLocation
        let visible = layout.visible(count: results.count, selected: anchor)
        if let target = layout.hitTest(point, visible: visible), target != index {
            index = target
        }
    }
    @Published var held = false
    @Published var trusted = false
    var commandHeld = false
    var filters = Filters()
    var choose: (Entry) -> Void = { _ in }
    var permissions: () -> Void = {}
    var settings: () -> Void = {}

    var results: [Entry] {
        filters.results(entries, query: query, trusted: trusted)
    }
    var selected: Entry? {
        let rows = results
        return rows.indices.contains(index) ? rows[index] : nil
    }
    func move(_ step: Int) { select(Selection.move(index, by: step, count: results.count)) }
}

struct Palette: View {
    @ObservedObject var deck: Deck
    let layout: StripLayout
    @Environment(\.colorScheme) private var scheme
    @FocusState private var editing: Bool

    private func label(_ entry: Entry) -> String {
        if entry.title.isEmpty || (deck.filters.groupApps && deck.query.isEmpty) { return entry.name }
        return entry.name + " — " + entry.title
    }

    private func tile(_ entry: Entry, index: Int) -> some View {
        let selected = deck.index == index
        let side = layout.tile
        let shape = RoundedRectangle(cornerRadius: side * 0.16, style: .continuous)
        return Button { deck.choose(entry) } label: {
            Image(nsImage: entry.app.icon ?? NSWorkspace.shared.icon(for: .applicationBundle))
                .resizable().interpolation(.high).scaledToFit()
                .frame(width: side * 0.91, height: side * 0.91)
                .opacity(entry.hidden ? 0.55 : 1)
                .frame(width: side, height: side)
                .background(shape.fill(Color.primary.opacity(selected ? (scheme == .dark ? 0.23 : 0.14) : 0)))
                .overlay(shape.strokeBorder(Color.primary.opacity(selected ? 0.14 : 0)))
                .overlay(alignment: .bottomTrailing) {
                    if entry.minimized {
                        Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.72)).padding(6)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .accessibilityLabel(label(entry))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        let rows = deck.results
        let visible = layout.visible(count: rows.count, selected: deck.anchor)
        VStack(spacing: 0) {
            if !deck.held {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(NSLocalizedString("Search apps and window titles", comment: ""), text: $deck.query)
                        .textFieldStyle(.plain).focused($editing).onAppear { editing = true }
                    if !deck.trusted {
                        Button(NSLocalizedString("Permissions", comment: ""), action: deck.permissions).buttonStyle(.plain)
                    }
                    ZenSettingsButton(action: deck.settings)
                }.font(.system(size: 16)).padding(.horizontal, 22).frame(height: 45)
                Divider().frame(height: 1)
            }
            if rows.isEmpty {
                Text(deck.query.isEmpty ? NSLocalizedString("No apps to switch to", comment: "") : NSLocalizedString("No matches", comment: ""))
                    .frame(maxHeight: .infinity)
            } else {
                HStack(spacing: layout.gap) {
                    ForEach(visible, id: \.self) { index in
                        tile(rows[index], index: index)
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
                Text(rows.indices.contains(deck.index) ? label(rows[deck.index]) : "")
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1).truncationMode(.middle).padding(.horizontal, 16)
                    .frame(height: layout.captionHeight).offset(y: -2)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .zenPanelStyle()
    }
}
