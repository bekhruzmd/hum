import SafariServices
import ServiceManagement
import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var settings: SettingsStore

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    var body: some View {
        SettingsForm {
            // App Identity Hero Header
            Section {
                HStack(spacing: 16) {
                    if let icon = NSImage(named: NSImage.applicationIconName) {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 48, height: 48)
                            .shadow(color: .black.opacity(0.18), radius: 4, x: 0, y: 2)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("Hum")
                                .font(.title3.weight(.semibold))
                            Text(Self.versionString)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(.quaternary))
                                .foregroundStyle(.secondary)
                        }
                        Text("Your music, around your Mac.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                ChoiceRow("Music player", selection: $settings.preferredPlayer, options: PreferredPlayer.allCases.map { ($0, $0.displayName) })
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in updateLaunchAtLogin(enabled) }
                if let launchAtLoginError {
                    Text(launchAtLoginError).foregroundStyle(.red)
                }
            } footer: {
                Text("Auto follows whichever player is playing.")
            }

            Section {
                Toggle("Song surprises", isOn: $settings.songMoments)
            } footer: {
                Text("A few songs play a short scene over your screen. Turn this off to keep the screen as it is.")
            }

            Section {
                Toggle("Safari videos in the island", isOn: $settings.safariVideos)
                if settings.safariVideos {
                    HStack {
                        Text("Hum in Safari")
                        Spacer()
                        Button("Turn On in Safari") {
                            SFSafariApplication.showPreferencesForExtension(withIdentifier: (Bundle.main.bundleIdentifier ?? "com.yourname.hum") + ".safari") { _ in }
                        }
                    }
                    DisclosureGroup("How to set it up") {
                        Text("1. Safari → Develop → Allow Unsigned Extensions. (Hum isn't signed by a registered developer yet, so Safari asks for this each time it opens.)\n2. Turn on Hum in Safari → Settings → Extensions.\n3. Allow it on every website.\n4. Play a video. Pause it and it steps away.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                Text("Videos")
            } footer: {
                Text("Safari only tells Hum which video is playing.")
            }

            ShortcutsSection(store: AppEnvironment.shared.hotkeyStore)

            PermissionsSection(environment: .shared)

            UpdatesSection(updater: AppEnvironment.shared.updater)

            Section {
                DisclosureGroup("What leaves your Mac") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(settings.netEaseLyrics
     ? "To find lyrics, Hum sends the song title, artist and length to LRCLIB and to NetEase Cloud Music (servers in China). You can turn NetEase off in Lyrics."
     : "To find lyrics, Hum sends the song title, artist and length to LRCLIB only.")
                        Text("Weather sends your approximate location to MET Norway, and Apple looks up the place name. Covers come from the player's or page's own server. Update checks ask GitHub. Safari video titles are never looked up, logged or sent.")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Privacy")
            } footer: {
                Text(settings.netEaseLyrics ? "No accounts, no analytics. Lyrics are looked up at LRCLIB and NetEase (China)."
                                            : "No accounts, no analytics. Lyrics are looked up at LRCLIB.")
            }

            Section {
                Button { NSApp.terminate(nil) } label: {
                    Label("Quit Hum", systemImage: "power").foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = error.localizedDescription
        }
    }
}

/// Version, update check and install.
struct UpdatesSection: View {
    @Bindable var updater: Updater

    var body: some View {
        Section("Updates") {
            HStack {
                status
                Spacer()
                switch updater.status {
                case .available:
                    Button("Install and Relaunch") { updater.install() }.buttonStyle(.borderedProminent)
                case .checking, .downloading, .installing:
                    ProgressView().controlSize(.small)
                default:
                    Button("Check Now") { updater.check() }
                }
            }
            Toggle("Check every day", isOn: $updater.checksDaily)
            Button { AppEnvironment.shared.windows.showWhatsNew() } label: {
                HStack { Text("What's New"); Spacer(); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch updater.status {
        case .idle: Text("Version \(Updater.currentVersion)").foregroundStyle(.secondary)
        case .checking: Text("Checking…").foregroundStyle(.secondary)
        case .upToDate: Text("Hum is up to date.").foregroundStyle(.secondary)
        case let .available(version, _): Text("Hum \(version) is available.").fontWeight(.semibold)
        case .downloading: Text("Downloading…").foregroundStyle(.secondary)
        case .installing: Text("Installing; Hum opens again in a moment.").foregroundStyle(.secondary)
        case let .failed(message): Text(message).foregroundStyle(.orange)
        }
    }
}
