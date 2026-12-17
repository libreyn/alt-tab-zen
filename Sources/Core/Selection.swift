import Foundation

public enum Selection {
    static func visible(count: Int, selected: Int, slots: Int) -> Range<Int> {
        let start = max(0, min(count - slots, selected - slots / 2))
        return start..<min(count, start + slots)
    }

    public static func move(_ index: Int, by step: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index + step) % count + count) % count
    }

    public static func matches(_ text: String, query: String) -> Bool {
        query.split(whereSeparator: { $0.isWhitespace }).allSatisfy {
            text.localizedStandardContains(String($0))
        }
    }

    public static func start(active: Int?, backwards: Bool, count: Int) -> Int {
        guard let active else { return backwards ? max(count - 1, 0) : 0 }
        return move(active, by: backwards ? -1 : 1, count: count)
    }
}
