import SwiftUI

/// The Settings window: a system sidebar of features (with "Off" badges) and one page per
/// feature, in the style of System Settings.
struct SettingsView: View {
    static let size = CGSize(width: 640, height: 600)
    static let sidebarWidth: CGFloat = 188

    let environment: AppEnvironment
    @State private var selection: SettingsPage
    @State private var search = ""
    @State private var forward = true
    @State private var hovered: SettingsPage?
    @Namespace private var sidebarSpace
    private var scheme: ColorScheme { SettingsTheme(palette: environment.nowPlaying.palette).scheme }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool

    init(environment: AppEnvironment, initialPage: SettingsPage = .nowPlaying) {
        self.environment = environment
        _selection = State(initialValue: initialPage)
    }

    var body: some View {
        let theme = SettingsTheme(palette: environment.nowPlaying.palette)
        HStack(spacing: 0) {
            sidebar
                .frame(width: Self.sidebarWidth)
                .background(.white.opacity(theme.isLight ? 0.28 : 0.04))
            Rectangle().fill(.primary.opacity(0.1)).frame(width: 0.75)
            ZStack {
                page(selection)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(selection)
                    .transition(SettingsMotion.page(forward: forward, reduceMotion: reduceMotion))
            }
            // Exactly the room beside the sidebar: a page a point too wide (type measures differently
            // between versions of macOS) must not push the window wider.
            .frame(width: Self.size.width - Self.sidebarWidth - 0.75)
            .clipped()
        }
        .frame(minWidth: 0, maxWidth: .infinity)
        .background(SettingsBackdrop(theme: theme))
        .environment(\.colorScheme, theme.scheme)
        .background(SettingsWindowLook(isLight: theme.isLight))
        .ignoresSafeArea()
        // Fill whatever the window gives; the window owns the fixed size.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { keyboardShortcuts }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Room for the window's traffic lights.
            Color.clear.frame(height: 38)

            searchField

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if visible(.nowPlaying) { row(.nowPlaying) }
                    let features = SettingsPage.features.filter(visible)
                    if !features.isEmpty {
                        sectionLabel("Features")
                        ForEach(features) { row($0) }
                    }
                }
                .padding(.horizontal, 10)
            }
            .scrollIndicators(.never)
            if visible(.general) {
                Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.75).padding(.horizontal, 16).padding(.vertical, 6)
                row(.general).padding(.horizontal, 10).padding(.bottom, 12)
            }
        }
        .overlay {
            if matches.isEmpty {
                VStack(spacing: 4) {
                    Text("No Results").font(.system(size: 13, weight: .semibold))
                    Text("Nothing matches “\(search)”.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 90)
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
                .onSubmit { if let first = matches.first { go(to: first) } }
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
        .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }

    private var matches: [SettingsPage] { SettingsPage.allCases.filter(visible) }

    /// Sidebar order, for keyboard navigation.
    private static let order: [SettingsPage] = [.nowPlaying] + SettingsPage.features + [.general]

    private static let shortcutPages = order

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
                Button("") { go(to: page) }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Every way to change page comes through here, so the page arrives from the right side.
    private func go(to page: SettingsPage) {
        guard page != selection else { return }
        let order = Self.order
        forward = (order.firstIndex(of: page) ?? 0) > (order.firstIndex(of: selection) ?? 0)
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : SettingsMotion.settle()) { selection = page }
    }

    private func step(_ delta: Int) {
        guard let index = Self.order.firstIndex(of: selection) else { return }
        go(to: Self.order[(index + delta + Self.order.count) % Self.order.count])
    }

    private func visible(_ page: SettingsPage) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        return page.title.lowercased().contains(query) || page.keywords.contains(query)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 12)
            .padding(.bottom, 2)
    }

    private func row(_ page: SettingsPage) -> some View {
        let selected = selection == page
        return Button {
            go(to: page)
        } label: {
            HStack(spacing: 9) {
                SettingsIconTile(page: page, size: 24)
                Text(page.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
                if isOff(page) {
                    Text("Off")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 34)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.white.opacity(scheme == .light ? 0.72 : 0.15))
                        .matchedGeometryEffect(id: "selection", in: sidebarSpace)
                } else if hovered == page {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(scheme == .light ? 0.25 : 0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? page : (hovered == page ? nil : hovered) }
        .help(shortcutHint(page))
        .accessibilityLabel(page.title + (isOff(page) ? ", off" : ""))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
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
        case .sound: return false
        case .screenSaver: return s.idleMinutes == 0 && !s.screensaverFeed
        case .nowPlaying, .lyrics, .general, .diary: return false
        }
    }

    // MARK: Pages

    @ViewBuilder
    private func page(_ page: SettingsPage) -> some View {
        switch page {
        case .nowPlaying: VStack(spacing: 0) {
                SettingsPageHeader(page: .nowPlaying)
                NowPlayingDashboard(environment: environment) { go(to: $0) }
            }
        case .island: IslandSettingsPage(settings: environment.settings)
        case .screenSaver: ScreenSaverSettingsPage(environment: environment)
        case .desktop: DesktopSettingsPage(settings: environment.settings)
        case .lyrics:
            VStack(spacing: 0) {
                SettingsPageHeader(page: .lyrics)
                LyricsSettingsTab(settings: environment.settings, palette: environment.nowPlaying.palette, environment: environment)
            }
        case .sound: SoundSettingsPage(environment: environment)
        case .diary: DiarySettingsPage(environment: environment)
        case .beatGlow: BeatGlowSettingsPage(environment: environment)
        case .general:
            VStack(spacing: 0) {
                SettingsPageHeader(page: .general)
                GeneralSettingsTab(settings: environment.settings)
            }
        }
    }
}
