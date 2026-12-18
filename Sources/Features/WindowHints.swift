import AppKit

struct WindowDisplay {
    let name: String
    let frame: CGRect
}

extension Entry {
    // Number only the indistinguishable rows. Never infer a Space from geometry.
    static func hints(for rows: [Entry], displays: [WindowDisplay]) -> [Int: String] {
        var hints = [Int: String]()
        for group in duplicateTitles(in: rows) {
            let names = group.map { index -> String in
                guard displays.count > 1, let bounds = rows[index].bounds, !bounds.isEmpty else { return "" }
                let center = CGPoint(x: bounds.midX, y: bounds.midY)
                let matches = displays.filter { $0.frame.contains(center) }
                guard matches.count == 1, let display = matches.first else { return "" }
                return display.name
            }
            let counts = Dictionary(grouping: names, by: { $0 })
            for (offset, index) in group.enumerated() {
                let name = names[offset]
                let number = counts[name]?.count != 1 || name.isEmpty ? "#\(offset + 1)" : ""
                hints[index] = [name, number].filter { !$0.isEmpty }.joined(separator: " ")
            }
        }
        return hints
    }
}
