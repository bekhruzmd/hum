import SwiftUI

/// The Settings window: a system sidebar of features (with "Off" badges) and one page per
/// feature, in the style of System Settings.
struct SettingsView: View {
    static let size = CGSize(width: 820, height: 600)
    static let sidebarWidth: CGFloat = 220

    let environment: AppEnvironment
    @State private var selection: SettingsPage
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    init(environment: AppEnvironment, initialPage: SettingsPage = .nowPlaying) {
        self.environment = environment
        _selection = State(initialValue: initialPage)
    }

    var body: some View {
        // A system split view: on macOS 26 the sidebar is Apple's floating Liquid Glass sidebar,
        // with native selection, keyboard navigation and accessibility.
        NavigationSplitView {
            sidebar
                // The list's own minimum width is what the split view honors when hosted
                // outside a SwiftUI scene; the column width alone left it at the default.
                .frame(minWidth: Self.sidebarWidth)
                .navigationSplitViewColumnWidth(Self.sidebarWidth)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            page(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(selection)
                .transition(.opacity)
        }
        // Fill whatever the window gives; the window owns the fixed size.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.15), value: selection)
        .background { keyboardShortcuts }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        List(selection: Binding<SettingsPage?>(get: { selection }, set: { if let page = $0 { selection = page } })) {
            if visible(.nowPlaying) { row(.nowPlaying) }
            let features = SettingsPage.features.filter(visible)
            if !features.isEmpty {
                Section("Features") {
                    ForEach(features) { row($0) }
                }
            }
            if visible(.general) {
                Section("Hum") { row(.general) }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) { searchField }
        .overlay {
            if matches.isEmpty {
                VStack(spacing: 4) {
                    Text("No Results").font(.system(size: 13, weight: .semibold))
                    Text("Nothing matches “\(search)”.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 40)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onSubmit { if let first = matches.first { selection = first } }
                .onExitCommand { search.isEmpty ? (searchFocused = false) : (search = "") }
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var matches: [SettingsPage] { SettingsPage.allCases.filter(visible) }

    /// Sidebar order, for keyboard navigation.
    private static let order: [SettingsPage] = [.nowPlaying] + SettingsPage.features + [.general]

    private static let shortcutPages = order.filter { $0 != .liquidGlass }

    /// ⌘F search, ⌘1–9 pages, ⌘↑/⌘↓ previous/next page, ⌘W or Esc close. Hum has no app
    /// menu (it lives in the menu bar), so these are wired here instead.
    private var keyboardShortcuts: some View {
        ZStack {
            Button("") { searchFocused = true }.keyboardShortcut("f")
            Button("") { environment.windows.closeSettings() }.keyboardShortcut("w")
            Button("") { if !searchFocused { environment.windows.closeSettings() } }.keyboardShortcut(.escape, modifiers: [])
            Button("") { step(-1) }.keyboardShortcut(.upArrow, modifiers: .command)
            Button("") { step(1) }.keyboardShortcut(.downArrow, modifiers: .command)
            ForEach(Array(Self.shortcutPages.prefix(9).enumerated()), id: \.offset) { index, page in
                Button("") { selection = page }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func step(_ delta: Int) {
        guard let index = Self.order.firstIndex(of: selection) else { return }
        selection = Self.order[(index + delta + Self.order.count) % Self.order.count]
    }

    private func visible(_ page: SettingsPage) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        return page.title.lowercased().contains(query) || page.keywords.contains(query)
    }

    private func row(_ page: SettingsPage) -> some View {
        Label {
            HStack {
                Text(page.title)
                Spacer(minLength: 4)
                if isOff(page) {
                    Text("Off").foregroundStyle(.secondary)
                }
            }
        } icon: {
            SettingsIconTile(page: page, size: 22)
        }
        .tag(page as SettingsPage?)
        .help(shortcutHint(page))
        .accessibilityLabel(page.title + (isOff(page) ? ", off" : ""))
    }

    private func shortcutHint(_ page: SettingsPage) -> String {
        guard let index = Self.shortcutPages.firstIndex(of: page), index < 9 else { return page.title }
        return "\(page.title)  ⌘\(index + 1)"
    }

    /// Features that are switched off show "Off" in the sidebar.
    private func isOff(_ page: SettingsPage) -> Bool {
        let s = environment.settings
        switch page {
        case .island: return !s.islandEnabled
        case .desktop: return s.desktopMode == .off
        case .beatGlow: return !s.beatGlowEnabled
        case .sound: return !s.needleDropSound && !s.crackleSound
        case .screenSaver: return s.idleMinutes == 0 && !s.screensaverFeed
        case .nowPlaying, .lyrics, .keys, .general, .liquidGlass: return false
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(_ page: SettingsPage) -> some View {
        switch page {
        case .liquidGlass: LiquidGlassSettingsPage(settings: environment.settings)
        case .nowPlaying: NowPlayingSettingsPage(environment: environment)
        case .island: IslandSettingsPage(settings: environment.settings)
        case .screenSaver: ScreenSaverSettingsPage(environment: environment)
        case .desktop: DesktopSettingsPage(settings: environment.settings)
        case .lyrics:
            VStack(spacing: 0) {
                SettingsPageHeader(page: .lyrics)
                LyricsSettingsTab(settings: environment.settings, palette: environment.nowPlaying.palette)
                    .scrollContentBackground(.hidden)
            }
        case .sound: SoundSettingsPage(environment: environment)
        case .beatGlow: BeatGlowSettingsPage(environment: environment)
        case .keys:
            VStack(spacing: 0) {
                SettingsPageHeader(page: .keys)
                ShortcutsSettingsTab(store: environment.hotkeyStore)
                    .scrollContentBackground(.hidden)
            }
        case .general:
            VStack(spacing: 0) {
                SettingsPageHeader(page: .general)
                GeneralSettingsTab(settings: environment.settings)
                    .scrollContentBackground(.hidden)
            }
        }
    }
}
