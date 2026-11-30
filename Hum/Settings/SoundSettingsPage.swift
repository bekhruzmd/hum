import SwiftUI

/// Where the sound plays, the headphones' battery, and Hum's own vinyl sounds.
struct SoundSettingsPage: View {
    let environment: AppEnvironment
    @State private var battery: BluetoothBattery.Levels?
    @State private var checking = false

    var body: some View {
        @Bindable var settings = environment.settings
        let outputs = environment.outputs
        SettingsPageScaffold(page: .sound) {
            if !outputs.devices.isEmpty {
                Section("Play on") {
                    ForEach(outputs.devices) { device in
                        Button { outputs.select(device) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: device.symbol).frame(width: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(device.name)
                                    if device.id == outputs.current?.id, device.isBluetooth { batteryRow(device) }
                                }
                                Spacer()
                                if device.id == outputs.current?.id {
                                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(device.id == outputs.current?.id ? .isSelected : [])
                    }
                }
            }
            Section {
                Toggle("Needle drop", isOn: $settings.needleDropSound)
                Toggle("Vinyl crackle", isOn: $settings.crackleSound)
                if settings.needleDropSound || settings.crackleSound {
                    HStack(spacing: 10) {
                        LabeledSlider(title: "Volume", value: $settings.soundVolume, range: 0...1, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                        Button { environment.sounds.playNeedleDrop(volume: Float(settings.soundVolume)) } label: {
                            Image(systemName: "play.fill").font(.system(size: 9))
                        }
                        .accessibilityLabel("Hear the needle drop")
                    }
                }
            } header: {
                Text("Vinyl")
            } footer: {
                Text("Made on your Mac by Hum itself.")
            }
        }
        .task(id: outputs.current?.id) { await check() }
    }

    @ViewBuilder
    private func batteryRow(_ device: OutputDevices.Device) -> some View {
        HStack(spacing: 8) {
            if let summary = battery?.summary {
                Label(summary, systemImage: "battery.75percent")
            } else {
                Text(checking ? "Checking battery…" : "Battery not reported")
            }
            Button { Task { await check() } } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.plain).disabled(checking).help("Check again")
        }
        .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 2)
    }

    private func check() async {
        battery = nil
        guard let device = environment.outputs.current, device.isBluetooth else { return }
        checking = true
        let levels = await BluetoothBattery.levels(for: device.name)
        guard !Task.isCancelled else { return }
        battery = levels
        checking = false
    }
}
