import AppKit
import DeckCore

extension NSRunningApplication {
    var deckID: String { bundleIdentifier ?? bundleURL?.path ?? localizedName ?? "pid-\(processIdentifier)" }
}

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var result: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &result)
    return result
}

private func frameOfWindow(_ window: AXUIElement) -> CGRect? {
    guard let origin = attribute(window, kAXPositionAttribute),
          let size = attribute(window, kAXSizeAttribute),
          CFGetTypeID(origin) == AXValueGetTypeID(),
          CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
    var point = CGPoint.zero
    var dimensions = CGSize.zero
    guard AXValueGetValue(origin as! AXValue, .cgPoint, &point),
          AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
    return CGRect(origin: point, size: dimensions)
}

struct Entry: SwitchTarget {
    var fullscreen = false
    var bounds: CGRect?
    var onVisibleSpace = false
    var appID: String { app.deckID }
    var hasWindow: Bool { window != nil }
    var hidden: Bool { app.isHidden }
    let app: NSRunningApplication
    let window: AXUIElement?
    var title: String
    var minimized: Bool
    var name: String { app.localizedName ?? "App" }
    var pid: pid_t { app.processIdentifier }

    func checkedForFocus(filters: Filters, query: String, visible: VisibleWindows?) -> Entry? {
        guard !app.isTerminated else { return nil }
        guard let window else { return self }
        var live = self
        if let state = attribute(window, kAXMinimizedAttribute) as? Bool {
            live.minimized = state
        } else if attribute(window, kAXRoleAttribute) == nil {
            // A closed window has no role. Some live windows just lack a minimize button.
            return nil
        }
        let rule = filters.rules[appID]
        if !query.isEmpty || rule?.titleContains.isEmpty == false {
            live.title = attribute(window, kAXTitleAttribute) as? String ?? ""
        }
        if filters.hideFullscreen || rule?.skipFullscreen == true {
            live.fullscreen = attribute(window, "AXFullScreen") as? Bool ?? fullscreen
        }
        if filters.screen != nil || visible != nil {
            live.bounds = frameOfWindow(window)
            live.onVisibleSpace = visible?.contains(pid, live.bounds) ?? false
        }
        return live
    }

    func focus() {
        guard !app.isTerminated else { NSSound.beep(); return }
        app.unhide()
        if let window, minimized {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        app.activate(options: [])
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            if AXUIElementPerformAction(window, kAXRaiseAction as CFString) != .success {
                NSSound.beep()
            }
        }
    }

    func toggleMinimize() {
        guard let window, let current = attribute(window, kAXMinimizedAttribute) as? Bool,
              AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString,
            current ? kCFBooleanFalse : kCFBooleanTrue) == .success else {
            NSSound.beep()
            return
        }
    }
}

// Only accessed on the inventory queue. Keep a bounded history of AX identities,
// so changes to a document title do not reset its position.
final class Inventory {
    private(set) var focusedFullscreen = false
    private var history: [AXUIElement] = []
    private var recentApps: [pid_t] = []

    func observe(_ app: NSRunningApplication, trusted: Bool) -> Bool {
        focusedFullscreen = false
        let pid = app.processIdentifier
        let changed = recentApps.first != pid
        if changed {
            recentApps.removeAll { $0 == pid }
            recentApps.insert(pid, at: 0)
            recentApps = Array(recentApps.prefix(128))
        }
        guard trusted else {
            history.removeAll()
            return changed
        }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.12)
        guard let value = attribute(root, kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return changed }
        let focused = value as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, 0.12)
        focusedFullscreen = attribute(focused, "AXFullScreen") as? Bool ?? false
        if let first = history.first, CFEqual(first, focused) { return changed }
        history.removeAll { CFEqual($0, focused) }
        history.insert(focused, at: 0)
        history = Array(history.prefix(128))
        return true
    }

    func scan(_ apps: [NSRunningApplication], trusted: Bool, locate: Bool, visibleOnly: Bool) -> [Entry] {
        let visible = trusted && visibleOnly ? VisibleWindows() : nil
        var rows: [Entry] = []
        for app in apps {
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.12)
            let windows = trusted ? attribute(root, kAXWindowsAttribute) as? [AXUIElement] : nil
            let start = rows.count
            for window in windows ?? [] {
                AXUIElementSetMessagingTimeout(window, 0.12)
                let role = attribute(window, kAXSubroleAttribute) as? String
                if role == kAXFloatingWindowSubrole { continue }
                let frame = locate || visibleOnly ? frameOfWindow(window) : nil
                rows.append(Entry(fullscreen: attribute(window, "AXFullScreen") as? Bool ?? false,
                    bounds: frame, onVisibleSpace: visible?.contains(app.processIdentifier, frame) ?? false,
                    app: app, window: window,
                    title: attribute(window, kAXTitleAttribute) as? String ?? "",
                    minimized: attribute(window, kAXMinimizedAttribute) as? Bool ?? false))
            }
            if rows.count == start {
                rows.append(Entry(app: app, window: nil, title: "", minimized: false))
            }
        }
        func rank(_ row: Entry) -> Int {
            if let window = row.window, let i = history.firstIndex(where: { CFEqual($0, window) }) {
                return i
            }
            return history.count + (recentApps.firstIndex(of: row.pid) ?? recentApps.count)
        }
        return rows.sorted { rank($0) < rank($1) }
    }
}
