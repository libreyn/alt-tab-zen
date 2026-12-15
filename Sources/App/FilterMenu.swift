import ZenCompatibility
import ZenUI
import UniformTypeIdentifiers
import AppKit
import DeckCore
import SwiftUI

extension Controller {
    var preferences: Filters {
        let defaults = UserDefaults.standard
        var filters = Filters()
        filters.groupApps = defaults.object(forKey:"groupApps") as? Bool ?? true
        filters.hideWindowless = defaults.object(forKey:"hideWindowless") as? Bool ?? true
        filters.hideFullscreen = defaults.bool(forKey:"hideFullscreen")
        filters.visibleSpacesOnly = defaults.bool(forKey:"visibleSpacesOnly")
        filters.hideMinimized = defaults.object(forKey: "hideMinimized") as? Bool ?? true
        filters.hideHidden = defaults.bool(forKey: "hideHidden")
        filters.minimizedLast = defaults.bool(forKey: "minimizedLast")
        filters.hiddenLast = defaults.bool(forKey: "hiddenLast")
        filters.rules = appRules
        filters.excluded = defaults.dictionary(forKey: "excludedApps") as? [String: String] ?? [:]
        return filters
    }

    @MainActor func populateStatusMenu(_ menu: NSMenu) {
        let caption: String
        if shortcutsPaused { caption = "Shortcuts paused" }
        else if keys.count != 2 { caption = "Shortcut conflict" }
        else if useCommandTab && !commandTab.active { caption = "Using ⌃⌥Tab only" }
        else { caption = useCommandTab ? "⌘Tab   ·   ⌃⌥Tab" : "⌃⌥Tab" }

        let header = NSMenuItem()
        let view = NSHostingView(rootView: MenuHeader(caption: caption))
        view.frame.size = view.fittingSize
        header.view = view
        menu.addItem(header)
        menu.addItem(.separator())

        @discardableResult
        func item(_ label:String, _ symbol:String, _ action:Selector? = nil) -> NSMenuItem {
            let button = menu.addItem(withTitle:label, action:action, keyEquivalent:"")
            button.target = self
            button.image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            return button
        }
        if !ZenPermissions.live.isTrusted {
            item("Enable \(ZenPermissions.accessibilityName())…","exclamationmark.triangle",#selector(permissions))
        }
        item("Search All Apps","magnifyingglass",#selector(search))
        item("Current App Windows","macwindow.on.rectangle",#selector(current))
        menu.addItem(.separator())
        let settings = preferences
        let sub = NSMenu()
        let rules = NSMenu()
        item("Excluded Apps (\(settings.excluded.count))","eye.slash").submenu = sub
        item("App Rules","slider.horizontal.3").submenu = rules
        populateAppMenus(sub, rules, settings)
        ZenStatusMenu.append(to: menu, product: "AltTabZen", target: self, settings: #selector(openSettings))
    }

    func showAppRules() {
        let rules = NSMenu()
        populateAppMenus(NSMenu(), rules, preferences)
        rules.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func populateAppMenus(_ sub: NSMenu, _ rules: NSMenu, _ settings: Filters) {
        var names = settings.excluded
        for (id, rule) in settings.rules { names[id] = rule.name }
        var icons: [String: NSImage] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app != .current {
            names[app.deckID] = app.localizedName ?? app.deckID
            if let icon = app.icon?.copy() as? NSImage {
                icon.size = NSSize(width: 16, height: 16)
                icons[app.deckID] = icon
            }
        }
        sub.addItem(withTitle: NSLocalizedString("Checked apps stay out of the switcher", comment: ""), action: nil, keyEquivalent: "")
        for (id, name) in names.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
            let edit = rules.addItem(withTitle: name, action: #selector(editRule(_:)), keyEquivalent: "")
            edit.target = self
            edit.representedObject = id
            edit.image = icons[id]
            edit.toolTip = id
            edit.state = settings.rules[id] == nil ? .off : .on
            let button = sub.addItem(withTitle: name, action: #selector(toggleApp(_:)), keyEquivalent: "")
            button.target = self
            button.representedObject = id
            button.toolTip = id
            button.image = icons[id]
            button.state = settings.excluded[id] == nil ? .off : .on
        }
        sub.addItem(.separator())
        sub.addItem(withTitle: NSLocalizedString("Choose other apps…", comment: ""), action: #selector(pickApp), keyEquivalent: "").target = self
    }

    @objc private func toggleApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        var excluded = preferences.excluded
        excluded[id] = excluded[id] == nil ? sender.title : nil
        UserDefaults.standard.set(excluded, forKey: "excludedApps")
    }

    @objc private func pickApp() {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.applicationBundle]
        picker.directoryURL = URL(fileURLWithPath: "/Applications")
        picker.allowsMultipleSelection = true
        picker.prompt = NSLocalizedString("Exclude", comment: "")
        NSApp.activate()
        guard picker.runModal() == .OK else { return }
        var excluded = preferences.excluded
        for url in picker.urls {
            excluded[Bundle(url: url)?.bundleIdentifier ?? url.path] = url.deletingPathExtension().lastPathComponent
        }
        UserDefaults.standard.set(excluded, forKey: "excludedApps")
    }
}


private struct MenuHeader: View {
    let caption: String
    var body: some View {
        HStack(spacing:10) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:42,height:42)
            VStack(alignment:.leading,spacing:3) {
                Text("AltTabZen").font(.headline)
                Text(caption).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength:0)
        }.padding(.horizontal,10).frame(width:248,height:58)
    }
}
