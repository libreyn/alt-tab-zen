import AppKit

// Quartz and Accessibility both use a top-left origin. AppKit screen frames use bottom-left.
extension NSScreen {
    var accessibilityFrame: CGRect {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
    }
}

// Public AX APIs do not expose a Space identifier. Match the visible WindowServer
// inventory by owner and geometry, without reading other apps' pixels or titles.
struct VisibleWindows {
    private var frames = [pid_t: [CGRect]]()

    init() {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let rows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        for row in rows {
            guard let pid = row[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            frames[pid, default: []].append(frame)
        }
    }

    func contains(_ pid: pid_t, _ bounds: CGRect?) -> Bool {
        guard let bounds else { return false }
        return frames[pid]?.contains {
            abs($0.minX - bounds.minX) <= 2 && abs($0.minY - bounds.minY) <= 2
                && abs($0.width - bounds.width) <= 2 && abs($0.height - bounds.height) <= 2
        } ?? false
    }
}
