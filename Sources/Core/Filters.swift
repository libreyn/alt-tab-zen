import CoreGraphics
import Foundation

public protocol SwitchTarget {
    var appID: String { get }
    var name: String { get }
    var title: String { get }
    var minimized: Bool { get }
    var hasWindow: Bool { get }
    var hidden: Bool { get }
    var fullscreen: Bool { get }
    var bounds: CGRect? { get }
    var onVisibleSpace: Bool { get }
}

public struct AppRule: Codable, Equatable {
    public var name: String
    public var skipWindowless = false
    public var skipFullscreen = false
    public var titleContains = ""
    public var pauseShortcuts = false
    public var pauseFullscreen = false
    public var letter: String?

    public init(name: String) { self.name = name }

    public func pauses(fullscreen: Bool) -> Bool {
        pauseShortcuts || (pauseFullscreen && fullscreen)
    }
}

public struct Filters {
    public var groupApps = true
    public var hideWindowless = true
    public var hideMinimized = true
    public var hideHidden = false
    public var hideFullscreen = false
    public var minimizedLast = false
    public var hiddenLast = false
    public var visibleSpacesOnly = false
    public var screen: CGRect?
    public var excluded: [String: String] = [:]
    public var rules: [String: AppRule] = [:]

    public init() {}

    public func groupsResults(query: String, trusted: Bool) -> Bool {
        groupApps && (!trusted || SearchQuery(query).isEmpty)
    }

    // Filtering precedes grouping so a rejected window never hides an eligible sibling.
    public func results<T: SwitchTarget>(_ rows: [T], query: String, trusted: Bool) -> [T] {
        let search = SearchQuery(query)
        var first = [T]()
        var initials = [T]()
        var deferredInitials = [T]()
        var last = [T]()
        for row in rows {
            if excluded[row.appID] != nil || (hideHidden && row.hidden) { continue }
            if row.minimized && hideMinimized { continue }
            if trusted {
                let rule = rules[row.appID]
                if !row.hasWindow && (hideWindowless || rule?.skipWindowless == true) { continue }
                if row.fullscreen && (hideFullscreen || rule?.skipFullscreen == true) { continue }
                if visibleSpacesOnly && !row.onVisibleSpace { continue }
                if let screen {
                    guard let frame = row.bounds, screen.contains(CGPoint(x: frame.midX, y: frame.midY)) else { continue }
                }
                if let text = rule?.titleContains, !text.isEmpty, row.title.localizedStandardContains(text) { continue }
            }
            let match: SearchQuery.Match
            if search.isEmpty {
                match = .literal
            } else {
                guard let hit = search.match(name: row.name, title: trusted ? row.title : "") else { continue }
                match = hit
            }
            if (minimizedLast && row.minimized) || (hiddenLast && row.hidden) {
                if match == .literal { last.append(row) } else { deferredInitials.append(row) }
            } else if match == .initials {
                initials.append(row)
            } else {
                first.append(row)
            }
        }
        let ordered = first + initials + last + deferredInitials
        guard groupsResults(query: query, trusted: trusted) else { return ordered }
        var seen = Set<String>()
        return ordered.filter { seen.insert($0.appID).inserted }
    }
}


// Scan results may arrive after a permission or location filter change.
public struct ScanContext: Equatable {
    public let trusted: Bool
    public let locate: Bool
    public let visibleOnly: Bool

    public init(trusted: Bool, locate: Bool, visibleOnly: Bool) {
        self.trusted = trusted
        self.locate = trusted && locate
        self.visibleOnly = trusted && visibleOnly
    }

    public func supports(_ requested: ScanContext) -> Bool {
        trusted == requested.trusted && (!requested.visibleOnly || visibleOnly)
            && (!requested.locate || locate || visibleOnly)
    }
}

extension Filters {
    // Keep the strip stable under the pointer, but validate the chosen window
    // at commit time. Only a grouped app choice can use a different window.
    public func focusTarget<T: SwitchTarget>(_ selection: T, siblings: [T],
                                              query: String, trusted: Bool,
                                              refresh: (T) -> T?) -> T? {
        guard trusted || !selection.hasWindow else { return nil }
        let maySubstitute = trusted && groupsResults(query: query, trusted: trusted) && selection.hasWindow
        var deferred: T?
        for candidate in [selection] + (maySubstitute ? siblings : []) {
            guard candidate.appID == selection.appID, candidate.hasWindow == selection.hasWindow,
                  let live = refresh(candidate), !results([live], query: query, trusted: trusted).isEmpty
            else { continue }
            if (minimizedLast && live.minimized) || (hiddenLast && live.hidden) {
                if deferred == nil { deferred = live }
            } else {
                return live
            }
        }
        return deferred
    }
}
