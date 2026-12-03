import SwiftUI

struct ScreenSaverSettingsPage: View {
    let environment: AppEnvironment

    private static let idleChoices = [0, 2, 5, 10, 15, 30]

    var body: some View {
        @Bindable var settings = environment.settings
        SettingsPageScaffold(page: .screenSaver) {
            Section {
                Toggle("Player on the lock screen", isOn: $settings.lockScreenPlayer).fontWeight(.semibold)
                    .disabled(!LockScreenController.isSupported)
                if !LockScreenController.isSupported {
                    Text("This version of macOS doesn't allow it.").foregroundStyle(.secondary)
                }
            } footer: {
                Text("While music plays. Click the cover to fill the screen with it, and again for the lyrics.")
            }

            if settings.lockScreenPlayer {
                Section {
                    Toggle("Record above the player", isOn: $settings.lockScreenRecord)
                    Toggle("Open lyrics when locking", isOn: $settings.lockScreenOpensLyrics)
                    MenuRow("Clock over the album", selection: $settings.lockClockFont, options: LockClockFont.allCases.map { ($0, $0.title) })
                    Toggle("Glass clock", isOn: $settings.lockClockGlass)
                } header: {
                    Text("Player")
                } footer: {
                    Text("Lyrics cover the sign-in field; click the background or Sign In to bring it back.")
                }
            }

            Section {
                HStack(spacing: 8) {
                    Toggle("Lock and unlock sounds", isOn: $settings.lockSounds)
                    Button { LockScreenController.lockSound?.play() } label: { Image(systemName: "play.fill").font(.system(size: 9)) }
                        .help("Hear the lock sound")
                        .accessibilityLabel("Hear the lock sound")
                }
            }

            Section {
                MenuRow("Start", selection: $settings.idleMinutes,
                        options: Self.idleChoices.map { ($0, $0 == 0 ? "Only when I ask" : "After \($0) minutes") })
                MenuRow("Look", selection: $settings.cinematicLook, options: CinematicLook.allCases.map { ($0, $0.displayName) })
                MenuRow("Lyrics", selection: $settings.cinematicEffect, options: LyricEffectKind.allCases.map { ($0, $0.displayName) })
                DisclosureGroup("More") {
                    ChoiceRow("Style", selection: $settings.idleStyle, options: IdleStyle.allCases.map { ($0, $0.displayName) })
                    Toggle("Player", isOn: $settings.idlePlayerBar)
                    if settings.idlePlayerBar {
                        LabeledSlider(title: "Player height", value: $settings.playerBottomInset, range: 0.08...0.32, step: 0.01) { "\(Int(($0 * 100).rounded()))%" }
                        Toggle("Hide it after 3 seconds", isOn: $settings.idleAutoHidePlayer)
                    }
                }
                Button { environment.idleScreen.show() } label: {
                    Label("Show It Now", systemImage: "play.fill").frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } header: {
                Text("Idle scene")
            } footer: {
                Text("Space plays or pauses, the arrows skip, Escape leaves.")
            }

            ScreensaverSection(settings: settings, writer: environment.screensaverFeed)
        }
    }
}

/// Install the Hum screensaver and keep its feed on.
struct ScreensaverSection: View {
    @Bindable var settings: SettingsStore
    let writer: ScreensaverFeedWriter
    @State private var installed = ScreensaverInstaller.isInstalled
    @State private var justInstalled = false
    @State private var error: String?

    var body: some View {
        Section {
            HStack {
                Text(installed ? "Installed" : "Not installed")
                Spacer()
                Button(installed ? "Reinstall" : "Install") { install() }
            }
            if installed {
                Toggle("Show the current song", isOn: $settings.screensaverFeed)
                MenuRow("Scene", selection: $settings.saverScene, options: SaverScene.allCases.map { ($0, $0.title) })
                HStack {
                    Text("Choose it in System Settings")
                    Spacer()
                    Button("Open…") { ScreensaverInstaller.openScreenSaverSettings() }
                }
            }
            if settings.screensaverFeed, let message = writer.deliveryError {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
            if justInstalled {
                Label("Installed. Close and reopen System Settings to reload Hum, then choose it under Other.",
                      systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.green)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Screensaver")
        } footer: {
            Text("Optional. After installing, pick Hum in \(ScreensaverInstaller.settingsLocation), and keep Hum running.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func install() {
        error = nil
        do {
            try ScreensaverInstaller.install()
            installed = true
            justInstalled = true
            settings.screensaverFeed = true
            ScreensaverInstaller.openScreenSaverSettings()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
