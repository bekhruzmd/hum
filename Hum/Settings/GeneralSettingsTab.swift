import SafariServices
import ServiceManagement
import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var settings: SettingsStore

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            // App Identity Hero Header
            Section {
                HStack(spacing: 16) {
                    if let icon = NSImage(named: NSImage.applicationIconName) {
                        Image(nsImage: icon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 56, height: 56)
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
                        Text("Your music around the notch, on the desktop and over the lock screen.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                Picker("Music player", selection: $settings.preferredPlayer) {
                    ForEach(PreferredPlayer.allCases) { player in
                        Text(player.displayName).tag(player)
                    }
                }
            } header: {
                Text("Playback Source")
            } footer: {
                Text("Hum automatically connects to whichever player is actively playing music when set to Auto.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(isOn: $settings.safariVideos) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show Safari's videos in the island")
                        Text("Play a video, on YouTube say: it shows in the island with play, pause and seek. Pause it and it steps away.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if settings.safariVideos {
                    HStack {
                        Text("Turn on Hum in Safari → Settings → Extensions, and allow it on every website.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Safari Extensions") {
                            SFSafariApplication.showPreferencesForExtension(withIdentifier: "com.yourname.hum.safari") { _ in }
                        }
                    }
                }
            } header: {
                Text("Safari")
            } footer: {
                Text("Safari only tells Hum which video is playing. Until Hum is signed by a registered developer, turn on Develop → Allow Unsigned Extensions in Safari first.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            PermissionsSection(environment: .shared)

            UpdatesSection(updater: AppEnvironment.shared.updater)

            Section("Startup") {
                Toggle("Launch Hum automatically at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in updateLaunchAtLogin(enabled) }
                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Privacy & Data") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.shield")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Private and local on your Mac")
                            .font(.subheadline.weight(.medium))
                        Text(settings.netEaseLyrics
     ? "To find lyrics, Hum sends the song title, artist and length to LRCLIB and to NetEase Cloud Music (servers in China). You can turn NetEase off in Lyrics. No accounts, no analytics, no telemetry."
     : "To find lyrics, Hum sends the song title, artist and length to LRCLIB only. No accounts, no analytics, no telemetry.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Weather sends your approximate location to MET Norway, and Apple looks up the place name. Covers come from the player's or page's own server. Update checks ask GitHub. Safari video titles are never looked up, logged or sent.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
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
            LabeledContent("Version", value: Updater.currentVersion)
            Toggle("Check for updates every day", isOn: $updater.checksDaily)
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
            Button("What's New") { AppEnvironment.shared.windows.showWhatsNew() }
        }
    }

    @ViewBuilder
    private var status: some View {
        switch updater.status {
        case .idle: Text("Hum checks GitHub for new versions.").foregroundStyle(.secondary)
        case .checking: Text("Checking…").foregroundStyle(.secondary)
        case .upToDate: Text("Hum is up to date.").foregroundStyle(.secondary)
        case let .available(version, _): Text("Hum \(version) is available.").fontWeight(.semibold)
        case .downloading: Text("Downloading…").foregroundStyle(.secondary)
        case .installing: Text("Installing; Hum opens again in a moment.").foregroundStyle(.secondary)
        case let .failed(message): Text(message).foregroundStyle(.orange)
        }
    }
}
