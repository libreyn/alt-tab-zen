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
        SearchQuery(query).match(name: text, title: "") != nil
    }

    public static func start(active: Int?, backwards: Bool, count: Int) -> Int {
        guard let active else { return backwards ? max(count - 1, 0) : 0 }
        return move(active, by: backwards ? -1 : 1, count: count)
    }
}

struct SearchQuery {
    enum Match { case literal, initials }
    let tokens: [String]
    var isEmpty: Bool { tokens.isEmpty }

    init(_ query: String) {
        tokens = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    // Keep app and title initials separate so a match cannot straddle the two.
    func match(name: String, title: String) -> Match? {
        var result = Match.literal
        for token in tokens {
            if name.localizedStandardContains(token) || title.localizedStandardContains(token) { continue }
            guard token.count >= 2,
                  initials(name).localizedStandardContains(token) || initials(title).localizedStandardContains(token)
            else { return nil }
            result = .initials
        }
        return result
    }

    private func initials(_ text: String) -> String {
        var letters = ""
        var previous: Character?
        for c in text {
            if c.isLetter || c.isNumber {
                if previous == nil || (previous?.isLowercase == true && c.isUppercase) {
                    letters.append(c)
                }
                previous = c
            } else {
                previous = nil
            }
        }
        return letters
    }
}
