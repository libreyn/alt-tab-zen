import Foundation

/// Keep the strip over its original screen point and attach the list below the
/// selected tile. Coordinates inside the panel are measured from the lower left.
public struct WindowListLayout {
    public static let rowHeight: CGFloat = 34
    public static let inset: CGFloat = 7
    public let panelFrame: CGRect
    public let stripOrigin: CGPoint
    public let listFrame: CGRect
    public let slots: Int

    public init(strip: StripLayout, screen: CGRect, visible: Range<Int>, selected: Int, count: Int) {
        let gap: CGFloat = 6
        let available = screen.height - strip.size.height - gap - 2 * Self.inset
        slots = min(count, 7, max(1, Int(available / Self.rowHeight)))
        let height = CGFloat(slots) * Self.rowHeight + 2 * Self.inset
        let width = min(360, floor(screen.width * 0.9))
        var icons = strip.centered(in: screen)
        icons.origin.y = max(icons.minY, screen.minY + height + gap)
        let offset = CGFloat(selected - visible.lowerBound) - CGFloat(visible.count - 1) / 2
        let center = icons.midX + offset * (strip.tile + strip.gap)
        let margin = min(16, floor((screen.width - width) / 2))
        let x = max(screen.minX + margin, min(screen.maxX - margin - width, floor(center - width / 2)))
        let rows = CGRect(x: x, y: icons.minY - gap - height, width: width, height: height)
        panelFrame = icons.union(rows)
        stripOrigin = CGPoint(x: icons.minX - panelFrame.minX, y: icons.minY - panelFrame.minY)
        listFrame = rows.offsetBy(dx: -panelFrame.minX, dy: -panelFrame.minY)
    }

    public func visible(count: Int, anchor: Int) -> Range<Int> {
        Selection.visible(count: count, selected: anchor, slots: slots)
    }

    public func hitTest(_ point: CGPoint, visible: Range<Int>) -> Int? {
        let content = listFrame.insetBy(dx: Self.inset, dy: Self.inset)
        guard content.contains(point) else { return nil }
        let index = visible.upperBound - 1 - Int((point.y - content.minY) / Self.rowHeight)
        return visible.contains(index) ? index : nil
    }
}
