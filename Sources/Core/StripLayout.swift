import Foundation

public struct IconSize: Equatable {
    public static let range = 64...144
    public static let automatic = IconSize(points: nil)
    public let points: Int?
    public var target: Int { points ?? 112 }

    public init(points: Int?) {
        self.points = points.map { min(Self.range.upperBound, max(Self.range.lowerBound, $0)) }
    }

    // Existing presets and slider values share the same string preference.
    public init(stored: String) {
        switch stored {
        case "small": self.init(points: 72)
        case "medium": self.init(points: 96)
        case "large": self.init(points: 128)
        default: self.init(points: Int(stored))
        }
    }
}

public struct StripLayout {
    public static let searchHeader: CGFloat = 46
    public let showsSearchBar: Bool
    public let tile: CGFloat
    public let slots: Int
    public let size: CGSize
    public let gap: CGFloat = 4
    public let captionHeight: CGFloat = 42
    public let topInset: CGFloat = 14

    public init(count: Int, screenWidth: CGFloat, showsSearchBar: Bool = true, iconSize: IconSize = .automatic) {
        let limit = floor(screenWidth * 0.9)
        let available = max(1, limit - 36)
        self.showsSearchBar = showsSearchBar
        let target = CGFloat(iconSize.target)
        let minimumTile = iconSize == .automatic ? 72 : target
        slots = min(max(count, 1), max(1, Int((available + gap) / (minimumTile + gap))))
        tile = min(target, floor((available + gap) / CGFloat(slots)) - gap)
        let width = 36 + CGFloat(slots) * (tile + gap) - gap
        let minimum: CGFloat = showsSearchBar ? 360 : (count == 0 ? 280 : 180)
        size = CGSize(width: min(limit, max(width, minimum)),
                      height: tile + captionHeight + topInset + (showsSearchBar ? Self.searchHeader : 0))
    }

    public func visible(count: Int, selected: Int) -> Range<Int> {
        Selection.visible(count: count, selected: selected, slots: slots)
    }

    public func centered(in screen: CGRect) -> CGRect {
        CGRect(x: floor(screen.midX - size.width / 2), y: floor(screen.midY - size.height / 2),
               width: size.width, height: size.height)
    }

    // AppKit window coordinates start at the lower left. The search field sits above the strip.
    public func hitTest(_ point: CGPoint, visible: Range<Int>) -> Int? {
        guard !visible.isEmpty, point.y >= captionHeight, point.y < captionHeight + tile else { return nil }
        let pitch = tile + gap
        let width = CGFloat(visible.count) * pitch - gap
        let x = point.x - (size.width - width) / 2
        guard x >= 0, x < width, x.truncatingRemainder(dividingBy: pitch) < tile else { return nil }
        return visible.lowerBound + Int(x / pitch)
    }
}

extension StripLayout {
    // Keep the search field in place as results change from icons to rows.
    public var searchSlots: Int {
        max(1, Int((size.height - Self.searchHeader - 2 * WindowListLayout.inset) / WindowListLayout.rowHeight))
    }

    public func searchRange(count: Int, anchor: Int) -> Range<Int> {
        Selection.visible(count: count, selected: anchor, slots: searchSlots)
    }

    public func searchHit(_ point: CGPoint, visible: Range<Int>) -> Int? {
        let inset = WindowListLayout.inset
        let y = size.height - Self.searchHeader - inset - point.y
        guard point.x >= inset, point.x < size.width - inset, y >= 0 else { return nil }
        let index = visible.lowerBound + Int(y / WindowListLayout.rowHeight)
        return visible.contains(index) ? index : nil
    }
}
