import AppKit
import AVFoundation
import CoreLocation
import EventKit
import SwiftUI

/// Everything Hum may ask macOS for, what each is used for, and whether it's on. Nothing is
/// requested by looking: macOS is only asked when you press Allow.
struct PermissionsSection: View {
    let environment: AppEnvironment
    @State private var players: [PlayerApp: PermissionState] = [:]
    @State private var location = PermissionState.unknown
    @State private var calendar = PermissionState.unknown
    @State private var camera = PermissionState.unknown

    var body: some View {
        Section {
            DisclosureGroup("Permissions") {
                ForEach([PlayerApp.spotify, .appleMusic], id: \.self) { player in
                    if NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.bundleIdentifier) != nil {
                        row("Control \(player.displayName)", "The song, its position and the buttons", players[player] ?? .unknown, pane: "Automation")
                    }
                }
                row("System audio", "Beat Glow and live scenes; only loudness is measured", audio, pane: "AudioCapture")
                row("Location", "Weather where you are, unless you typed a city", location, pane: "LocationServices") {
                    environment.weather.start()
                    environment.weather.refresh(force: true)
                }
                row("Calendar", "Today's events in the island", calendar, pane: "Calendars") { environment.calendar.start() }
                row("Camera", "The mirror in the expanded island, only while it's on", camera, pane: "Camera") {
                    AVCaptureDevice.requestAccess(for: .video) { _ in }
                }
            }
            // On one row: on the section it would run once for each.
            .task {
                // Reflects changes made in System Settings while this page is open.
                while !Task.isCancelled {
                    await refresh()
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        } footer: {
            Text("After an update macOS may ask again. On but not working? Switch it off and on.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func row(_ title: String, _ use: String, _ state: PermissionState, pane: String,
                     ask: (() -> Void)? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(use).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch state {
            case .on:
                Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
            case .notAsked where ask != nil:
                Button("Allow") { ask?() }
            case .off, .notAsked:
                Button("Open Settings") { open(pane) }
            case .unknown:
                Text("Known once it's used").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// macOS has no way to ask about this one, so it's judged by whether sound arrives.
    private var audio: PermissionState {
        switch environment.audio.status {
        case .listening: return environment.audio.meter.read().heardSomething ? .on : .unknown
        case .cannotHear: return .off
        case .off, .starting, .unsupported, .failed: return .unknown
        }
    }

    private func refresh() async {
        players = await Task.detached(priority: .utility) {
            Dictionary(uniqueKeysWithValues: [PlayerApp.spotify, .appleMusic].map { ($0, PermissionState.automation(of: $0.bundleIdentifier)) })
        }.value
        location = .init(location: CLLocationManager().authorizationStatus)
        camera = .init(camera: AVCaptureDevice.authorizationStatus(for: .video))
        calendar = .init(calendar: EKEventStore.authorizationStatus(for: .event))
    }

    private func open(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }
}

enum PermissionState: Equatable, Sendable {
    case on, off, notAsked, unknown

    init(location status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .denied, .restricted: self = .off
        default: self = .on
        }
    }

    init(camera status: AVAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .authorized: self = .on
        default: self = .off
        }
    }

    init(calendar status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .fullAccess, .authorized: self = .on
        default: self = .off
        }
    }

    /// Checks without asking. Only known while the player runs; may block, so not on the main thread.
    static func automation(of bundleID: String) -> PermissionState {
        guard let target = NSAppleEventDescriptor(bundleIdentifier: bundleID).aeDesc else { return .unknown }
        switch AEDeterminePermissionToAutomateTarget(target, typeWildCard, typeWildCard, false) {
        case noErr: return .on
        case OSStatus(errAEEventNotPermitted): return .off
        case OSStatus(errAEEventWouldRequireUserConsent): return .notAsked
        default: return .unknown
        }
    }
}
