import AppKit
import SwiftUI

struct ShortcutsSection: View {
    let store: HotkeyStore

    var body: some View {
        Section {
            DisclosureGroup("Keyboard shortcuts") {
                ForEach(HotkeyAction.allCases) { action in
                    LabeledContent(action.displayName) {
                        ShortcutRecorder(store: store, action: action)
                    }
                }
                HStack(alignment: .top) {
                    Text("They work in any app. Click one, then press new keys with ⌘, ⌃ or ⌥. ⎋ cancels, ⌫ clears.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Restore") { store.resetToDefaults() }
                }
            }
        }
    }
}

/// Click to record a new global shortcut for one action.
struct ShortcutRecorder: View {
    let store: HotkeyStore
    let action: HotkeyAction

    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            isRecording ? stop() : start()
        } label: {
            Text(isRecording ? "Press keys…" : (store.bindings[action]?.displayString ?? "None"))
                .monospacedDigit()
                .frame(minWidth: 96)
        }
        .foregroundStyle(isRecording ? Color.accentColor : .primary)
        .accessibilityLabel("\(action.displayName) shortcut")
        .accessibilityValue(store.bindings[action]?.displayString ?? "None")
        .onDisappear(perform: stop)
    }

    private func start() {
        stop()
        isRecording = true
        store.isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(keyCode: event.keyCode, flags: event.modifierFlags) }
            return nil
        }
    }

    private func record(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        let relevant = flags.intersection([.command, .option, .control, .shift])
        if relevant.isEmpty && keyCode == 53 { // Escape
            stop()
            return
        }
        if relevant.isEmpty && (keyCode == 51 || keyCode == 117) { // Delete / Forward Delete
            store.set(nil, for: action)
            stop()
            return
        }
        let combo = KeyCombo(keyCode: keyCode, flags: relevant)
        guard combo.hasRequiredModifier else {
            NSSound.beep()
            return
        }
        store.set(combo, for: action)
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if isRecording { store.isRecording = false }
        isRecording = false
    }
}
