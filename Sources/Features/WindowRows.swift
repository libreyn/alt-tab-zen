import DeckCore
import SwiftUI
import ZenUI

struct WindowCount: View {
    let count: Int
    let selection: Int?

    var body: some View {
        HStack(spacing: 3) {
            if let selection {
                Text("\(selection + 1) / \(count)")
            } else {
                Image(systemName: "arrow.down")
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
                            ?? "\(count) windows. Press Down Arrow to choose a window.")
    }
}

struct WindowRows: View {
    let list: WindowList
    let choose: (Entry) -> Void

    var body: some View {
        let layout = list.layout
        let visible = layout.visible(count: list.rows.count, anchor: list.anchor)
        VStack(spacing: 0) {
            ForEach(visible, id: \.self) { index in
                let item = list.rows[index]
                let selected = list.index == index
                let title = item.title.isEmpty ? "Window \(index + 1)" : item.title
                Button { choose(item) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.minimized ? "minus.circle" : "macwindow")
                            .frame(width: 18).foregroundStyle(.secondary)
                        Text(title)
                            .lineLimit(1).truncationMode(.middle)
                            .fontWeight(selected ? .semibold : .regular)
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark").fontWeight(.semibold)
                        }
                    }
                    .font(.system(size: 14))
                    .padding(.horizontal, 10)
                    .frame(height: WindowListLayout.rowHeight)
                    .background(.primary.opacity(selected ? 0.14 : 0),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(false)
                .accessibilityLabel(title)
                .accessibilityValue(item.minimized ? "Minimized" : "")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(WindowListLayout.inset)
        .frame(width: layout.listFrame.width, height: layout.listFrame.height)
        .zenPanelStyle()
    }
}
