import AppKit
import DeckCore
import SwiftUI
import ZenSystem
import ZenUI

extension Controller {
    @MainActor @objc func openSettings() {
        dismiss()
        if let request = environment?.requestSettings { request(); return }
        settingsWindow?.close()
        let window = ZenSettingsWindow.make(product: "SwitchZen") {
            settingsView()
        }
        settingsWindow = window
        ZenSettingsWindow.show(window)
    }
}

@MainActor
struct SwitcherSettings: View {
    let owner: Controller
    @ObservedObject var services: ZenServices
    var initial: ZenSection = .primary
    @AppStorage("useCommandTab") private var commandTab = true
    @AppStorage("alternateShortcut") private var alternate: AlternateShortcut = .controlOption
    @AppStorage("searchShortcut") private var search: SearchShortcut = .slash
    @AppStorage("windowShortcut") private var windows: WindowShortcut = .down
    @State private var unavailable: AlternateShortcut?
    @AppStorage("groupApps") private var grouped = true
    @AppStorage("alwaysShowSearchBar") private var alwaysShowSearchBar = true
    @AppStorage("iconSize") private var size = "automatic"
    @AppStorage("hideWindowless") private var windowless = true
    @AppStorage("hideFullscreen") private var fullscreen = false
    @AppStorage("visibleSpacesOnly") private var visibleSpaces = false
    @AppStorage("currentScreen") private var currentScreen = false
    @AppStorage("hideMinimized") private var hideMinimized = true
    @AppStorage("minimizedLast") private var minimizedLast = false
    @AppStorage("hideHidden") private var hideHidden = false
    @AppStorage("hiddenLast") private var hiddenLast = false

    var body: some View {
        ZenSettings(tabs: ZenTabs("Switcher", "Window Filters"), services: services, height: 510,
                    accessibilityHint: "Enable access for ⌘Tab and individual windows. \(alternate.rawValue) can still switch apps.",
                    permissions: owner.permissions, initial: initial) { section in
            Form {
                if section == .primary { switcher } else { windowFilters }
            }
        } footer: {
            Button { owner.showAppRules() } label: { Label("App Rules…", systemImage: "slider.horizontal.3") }
        }
            .onChange(of: commandTab) { _,_ in owner.changed() }
            .onChange(of: currentScreen) { _,_ in owner.changed() }
            .onChange(of: visibleSpaces) { _,_ in owner.changed() }
    }

    private var sizeSlider: some View {
        let iconSize = IconSize(stored: size)
        let range = IconSize.range
        let points = Binding<Double>(get: { Double(iconSize.target) },
                                     set: { size = String(Int($0.rounded())) })
        return HStack(spacing: 8) {
            Slider(value: points, in: Double(range.lowerBound)...Double(range.upperBound)) {
                Text("Icon size")
            }
            .labelsHidden().frame(width: 148)
            .accessibilityValue("\(iconSize.target) points")
            Text(iconSize == .automatic ? "≤\(iconSize.target) pt" : "\(iconSize.target) pt")
                .monospacedDigit().frame(width: 56, alignment: .trailing)
            Button { size = "automatic" } label: { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(.borderless).disabled(iconSize == .automatic)
                .accessibilityLabel("Reset to automatic sizing")
                .help("Automatically fit icons up to 112 pt")
        }
    }

    @ViewBuilder private var switcher: some View {
        Section {
            Toggle(isOn: $commandTab) { Label("Replace macOS ⌘Tab", systemImage: "command") }
            Toggle(isOn: $grouped) { Label("One icon per app", systemImage: "square.stack") }
            Toggle(isOn: $alwaysShowSearchBar) {
                Label("Always show search bar", systemImage: "magnifyingglass")
            }
            LabeledContent { sizeSlider } label: { Label("Icon size", systemImage: "square.grid.2x2") }
        } header: {
            Text("Switching")
        } footer: {
            if !services.trusted && commandTab {
                Button("Enable access for ⌘Tab…", action: owner.permissions)
            }
        }
        Section {
            Picker("Alternate switcher", selection: Binding(get: { alternate }, set: { choice in
                guard choice != alternate else { unavailable = nil; return }
                if owner.bindKeys(choice) {
                    alternate = choice
                    unavailable = nil
                } else {
                    unavailable = choice
                }
            })) {
                ForEach(AlternateShortcut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .disabled(owner.shortcutsPaused)
            Picker("Search", selection: $search) {
                ForEach(SearchShortcut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if grouped && commandTab && services.trusted {
                Picker("Show windows during ⌘Tab", selection: $windows) {
                    ForEach(WindowShortcut.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
        } header: {
            Text("Switcher shortcuts")
        } footer: {
            if let unavailable {
                Text("\(unavailable.rawValue) unavailable. Kept \(alternate.rawValue).").foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder var windowFilters: some View {
        Section("Include in switcher") {
            mode("Minimized windows",hide:$hideMinimized,last:$minimizedLast)
            mode("Hidden apps",hide:$hideHidden,last:$hiddenLast)
            Toggle("Skip apps without windows",isOn:$windowless)
            Toggle("Skip full-screen windows",isOn:$fullscreen)
        }
        Section("Displays and Spaces") {
            Toggle("Only on display under pointer",isOn:$currentScreen)
            Toggle("Only windows on visible desktops",isOn:$visibleSpaces)
        }
        if !services.trusted {
            Button("Enable access for window filters…") { owner.permissions() }
        }
    }

    func mode(_ title:String,hide:Binding<Bool>,last:Binding<Bool>) -> some View {
        Picker(title,selection:Binding(get:{ hide.wrappedValue ? 2 : last.wrappedValue ? 1 : 0 },set:{ value in
            hide.wrappedValue = value == 2
            last.wrappedValue = value == 1
        })) {
            Text("Show").tag(0)
            Text("Show last").tag(1)
            Text("Exclude").tag(2)
        }
    }
}
