import DeckCore
import Foundation

enum BundleMigration {
    static let current = "com.thezensuite.SwitchZen"
    static let priorRelease = "com.thezensuite.AltTabZen"
    static let previous = "io.github.chanjeon-dev.AltTabZen"
    private static let marker = "zenSuitePreferencesImported"
    private static let keys = [
        "alternateShortcut", "searchShortcut", "windowShortcut", "alwaysShowSearchBar",
        "useCommandTab", "groupApps", "iconSize", "hideWindowless",
        "hideFullscreen", "visibleSpacesOnly", "currentScreen", "hideMinimized",
        "minimizedLast", "hideHidden", "hiddenLast", "appRules",
        "excludedApps", "SUEnableAutomaticChecks", "SUAutomaticallyUpdate", "SUSendProfileInfo"
    ]

    static func run(defaults: UserDefaults = .standard, source: String = priorRelease, target: String = current) {
        let existing = defaults.persistentDomain(forName: target) ?? [:]
        guard existing[marker] == nil else { return }
        let fallback = source == priorRelease ? previous : source
        guard let old = defaults.persistentDomain(forName: source)
                ?? defaults.persistentDomain(forName: fallback) else { return }
        var result = [String: Any]()
        for key in keys where existing[key] == nil {
            result[key] = old[key]
        }
        if var excluded = result["excludedApps"] as? [String: String] {
            addAliases(to: &excluded)
            result["excludedApps"] = excluded
        }
        if let data = result["appRules"] as? Data,
           var rules = try? JSONDecoder().decode([String: AppRule].self, from: data) {
            addAliases(to: &rules)
            if let encoded = try? JSONEncoder().encode(rules) { result["appRules"] = encoded }
        }
        result[marker] = true
        defaults.setPersistentDomain(existing.merging(result) { current, _ in current }, forName: target)
    }

    // Users can update the three utilities independently.
    private static let aliases = [
        "io.github.chanjeon-dev.BarZen": "com.thezensuite.BarZen",
        "dev.chanjeon.CmdVZen": "com.thezensuite.CmdVZen"
    ]

    private static func addAliases<T>(to values: inout [String: T]) {
        for (legacy, updated) in aliases where values[updated] == nil {
            values[updated] = values[legacy]
        }
    }
}
