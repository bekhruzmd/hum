import SwiftUI

/// Where the sound plays: every output, the headphones' battery, and what the island says.
struct HeadphonesSettingsPage: View {
    let environment: AppEnvironment
    @State private var battery: BluetoothBattery.Levels?
    @State private var checking = false

    var body: some View {
        @Bindable var settings = environment.settings
        let outputs = environment.outputs
        SettingsPageScaffold(page: .headphones) {
            if let current = outputs.current {
                Section {
                    HStack(spacing: 18) {
                        Image(systemName: current.symbol)
                            .font(.system(size: 44, weight: .light))
                            .frame(width: 76, height: 76)
                            .background(.white.opacity(0.06), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(current.name).font(.system(size: 17, weight: .bold))
                            Text("Playing here now").font(.system(size: 12)).foregroundStyle(.secondary)
                            if current.isBluetooth { batteryRow(current) }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }
            }
            Section("Play on") {
                ForEach(outputs.devices) { device in
                    Button { outputs.select(device) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: device.symbol).frame(width: 24)
                            Text(device.name)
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
            Section {
                Toggle("Show in the island when the output changes", isOn: $settings.islandNotices)
            } footer: {
                Text("Headphones appear as they connect, then show their battery. This switch also covers timer and tray messages.")
                    .font(.caption).foregroundStyle(.secondary)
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
