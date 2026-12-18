import DeckCore
import SwiftUI
import ZenUI

struct WindowCount: View {
    let count: Int
    let selection: Int?
    var shortcut: SwitcherKey = .down

    var body: some View {
        HStack(spacing: 3) {
            if let selection {
                Text("\(selection + 1) / \(count)")
            } else {
                if shortcut == .down || shortcut == .up {
                    Image(systemName: shortcut == .down ? "arrow.down" : "arrow.up")
                } else {
                    Text(shortcut.label)
                }
                Text("\(count)")
            }
        }
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(.primary.opacity(0.08), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(selection.map { "Window \($0 + 1) of \(count)" }
                            ?? "\(count) windows. Press \(shortcut.name) to choose a window.")
    }
}

struct WindowRows: View {
    let list: WindowList
    let displays: [WindowDisplay]
    let choose: (Entry) -> Void

    var body: some View {
        let layout = list.layout
        ResultRows(rows: list.rows, visible: layout.visible(count: list.rows.count, anchor: list.anchor),
                   selected: list.index, displays: displays, searching: false, choose: choose)
            .frame(width: layout.listFrame.width, height: layout.listFrame.height)
            .zenPanelStyle()
    }
}

struct ResultRows: View {
    let rows: [Entry]
    let visible: Range<Int>
    let selected: Int
    let displays: [WindowDisplay]
    let searching: Bool
    let choose: (Entry) -> Void

    var body: some View {
        let hints = Entry.hints(for: rows, displays: displays)
        VStack(spacing: 0) {
            ForEach(visible, id: \.self) { index in
                let item = rows[index]
                let active = selected == index
                let title = item.title.isEmpty ? (searching ? item.name : "Window \(index + 1)") : item.title
                let app = searching && !item.title.isEmpty ? item.name : ""
                let hint = hints[index] ?? ""
                Button { choose(item) } label: {
                    HStack(spacing: 9) {
                        if searching {
                            Image(nsImage: item.app.icon ?? NSWorkspace.shared.icon(for: .applicationBundle))
                                .resizable().scaledToFit().frame(width: 20, height: 20)
                                .opacity(item.hidden ? 0.55 : 1)
                        }
                        if !searching || item.minimized {
                            Image(systemName: item.minimized ? "minus.circle" : "macwindow")
                                .frame(width: 18).foregroundStyle(.secondary)
                        }
                        Text(title).truncationMode(.middle).fontWeight(active ? .semibold : .regular)
                            .layoutPriority(1)
                        Spacer(minLength: 0)
                        if !app.isEmpty { Text(app).font(.callout).foregroundStyle(.secondary) }
                        if !hint.isEmpty {
                            Text(hint).font(.callout).foregroundStyle(.secondary)
                                .truncationMode(.middle).frame(maxWidth: 126, alignment: .trailing)
                                .layoutPriority(2)
                        }
                        Image(systemName: "checkmark").fontWeight(.semibold).opacity(active ? 1 : 0)
                    }
                    .lineLimit(1)
                    .font(.system(size: 14))
                    .padding(.horizontal, 10)
                    .frame(height: WindowListLayout.rowHeight)
                    .background(.primary.opacity(active ? 0.14 : 0),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(false)
                .accessibilityLabel([app, title, hint].filter { !$0.isEmpty }.joined(separator: ", "))
                .accessibilityValue(item.minimized ? "Minimized" : "")
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(WindowListLayout.inset)
    }
}
