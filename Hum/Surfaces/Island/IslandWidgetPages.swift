import SwiftUI
import UniformTypeIdentifiers

// Pages the open island can swipe to past the music: weather, calendar, timer, notes, tasks
// and a tray for files. Each fits the same content area as the player page.

struct IslandWidgetHeader: View {
    let symbol: String
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            Spacer()
            if let trailing {
                Text(trailing).font(.system(size: 11, weight: .medium)).foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: Weather

struct IslandWeatherPage: View {
    let weather: WeatherStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IslandWidgetHeader(symbol: "location.fill", title: weather.now?.place ?? "Weather")
            if let now = weather.now {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: WeatherParser.sfSymbol(for: now.symbolCode))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 26))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(WeatherStore.format(now.temperature))
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text(WeatherParser.describe(now.symbolCode))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let high = now.high, let low = now.low {
                        VStack(alignment: .trailing, spacing: 4) {
                            Label(WeatherStore.format(high), systemImage: "arrow.up").labelStyle(.titleAndIcon)
                            Label(WeatherStore.format(low), systemImage: "arrow.down").labelStyle(.titleAndIcon)
                        }
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                if !now.hours.isEmpty {
                    HStack(spacing: 0) {
                        ForEach(now.hours, id: \.time) { hour in
                            VStack(spacing: 2) {
                                Text(hour.time.formatted(.dateTime.hour()))
                                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                                Image(systemName: WeatherParser.sfSymbol(for: hour.symbolCode))
                                    .symbolRenderingMode(.multicolor).font(.system(size: 13)).frame(height: 15)
                                Text(WeatherStore.format(hour.temperature))
                                    .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            } else {
                IslandWidgetMessage(text: message, button: weatherButtonTitle, action: weatherAction)
            }
        }
        .onAppear { weather.start() }
    }

    private var message: String {
        switch weather.status {
        case .needsLocation: return "Allow Location for Hum, or type a city in Settings → Island."
        case .failed: return "Couldn't get the forecast. It tries again in a few minutes."
        case .idle: return "Allow Location for a local forecast, or type a city in Settings → Island."
        default: return "Getting the forecast…"
        }
    }

    private var weatherButtonTitle: String? {
        switch weather.status {
        case .idle:
            return weather.locationAuthorization == .denied || weather.locationAuthorization == .restricted
                ? "Open Location Settings" : "Allow Location"
        case .needsLocation: return "Open Location Settings"
        case .failed: return "Try Again"
        default: return nil
        }
    }

    private var weatherAction: () -> Void {
        {
            switch weather.status {
            case .idle:
                if weather.locationAuthorization == .denied || weather.locationAuthorization == .restricted {
                    Self.openLocationSettings()
                } else { weather.requestLocationAccess() }
            case .needsLocation: Self.openLocationSettings()
            default: weather.refresh(force: true)
            }
        }
    }

    private static func openLocationSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
    }
}

struct IslandWidgetMessage: View {
    let text: String
    var button: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let button {
                Button(button, action: action).buttonStyle(.bordered).controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: Calendar

struct IslandCalendarPage: View {
    let calendar: CalendarStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            IslandWidgetHeader(symbol: "calendar", title: Date().formatted(.dateTime.weekday(.wide).day().month()))
            switch calendar.access {
            case .denied:
                IslandWidgetMessage(text: "Allow Hum to see your calendars to show today's events here.",
                                    button: "Open Calendar Settings") { CalendarStore.openPrivacySettings() }
            case .notAsked:
                IslandWidgetMessage(text: "Show today's events in the island.", button: "Allow Calendar") { calendar.requestAccess() }
            case .granted:
                if calendar.events.isEmpty {
                    IslandWidgetMessage(text: "Nothing else on your calendar today.")
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(calendar.events.prefix(3)) { event in
                            Button { calendar.openCalendar() } label: { row(event) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .onAppear { calendar.start() }
    }

    private func row(_ event: CalendarStore.Event) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(Color(nsColor: event.color)).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                Text(timeText(event)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if event.start <= Date(), !event.isAllDay {
                Text("Now").font(.system(size: 10, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color(nsColor: event.color).opacity(0.35), in: Capsule())
            }
        }
        .contentShape(Rectangle())
    }

    private func timeText(_ event: CalendarStore.Event) -> String {
        if event.isAllDay { return "All day" }
        let style = Date.FormatStyle.dateTime.hour().minute()
        return "\(event.start.formatted(style)) – \(event.end.formatted(style))"
    }
}

// MARK: Timer

struct IslandTimerPage: View {
    let timer: IslandTimerStore
    /// In the wide island's narrower column: no ring, shorter preset names.
    var narrow = false
    private let presets: [TimeInterval] = [60, 5 * 60, 10 * 60, 25 * 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IslandWidgetHeader(symbol: "timer", title: "Timer")
            HStack(spacing: 14) {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    let remaining = timer.remaining(at: context.date)
                    if !narrow { ZStack {
                        Circle().stroke(.white.opacity(0.12), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: timer.isActive ? remaining / max(1, timer.duration) : 1)
                            .stroke(Color.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 44, height: 44) }
                    Text(IslandTimerStore.format(remaining))
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                }
                Spacer()
                if timer.isActive {
                    roundButton(timer.isRunning ? "pause.fill" : "play.fill", tint: .orange) {
                        timer.isRunning ? timer.pause() : timer.start()
                    }
                    roundButton("xmark", tint: .gray) { timer.reset() }
                } else {
                    roundButton("play.fill", tint: .orange) { timer.start() }
                }
            }
            if !timer.isActive {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { preset in
                        Button("\(Int(preset / 60))\(narrow ? "m" : " min")") { timer.setDuration(preset) }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(timer.duration == preset ? AnyShapeStyle(Color.orange.opacity(0.35)) : AnyShapeStyle(.quaternary), in: Capsule())
                    }
                    Spacer()
                    Stepper("", onIncrement: { timer.setDuration(timer.duration + 60) },
                            onDecrement: { timer.setDuration(timer.duration - 60) })
                        .labelsHidden()
                        .controlSize(.small)
                }
            }
        }
    }

    private func roundButton(_ symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.3), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(MusicBarButtonStyle())
    }
}

// MARK: Notes

struct IslandNotesPage: View {
    @Bindable var jots: JotStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            IslandWidgetHeader(symbol: "note.text", title: "Note")
            TextEditor(text: $jots.note)
                .font(.system(size: 12.5))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if jots.note.isEmpty {
                        Text("Jot something down…").font(.system(size: 12.5)).foregroundStyle(.tertiary)
                            .padding(.horizontal, 11).padding(.vertical, 6).allowsHitTesting(false)
                    }
                }
        }
    }
}

// MARK: Tasks

struct IslandTasksPage: View {
    let jots: JotStore
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            IslandWidgetHeader(symbol: "checklist", title: "Tasks",
                               trailing: jots.tasks.isEmpty ? nil : "\(jots.tasks.filter { !$0.done }.count) left")
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(jots.tasks) { task in
                        HStack(spacing: 8) {
                            Button { withAnimation(.snappy) { jots.toggle(task) } } label: {
                                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 14))
                                    .foregroundStyle(task.done ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
                            }
                            .buttonStyle(.plain)
                            Text(task.title)
                                .font(.system(size: 12.5))
                                .strikethrough(task.done)
                                .foregroundStyle(task.done ? .secondary : .primary)
                                .lineLimit(1)
                            Spacer()
                            Button { jots.remove(task) } label: {
                                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            TextField("New task", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .padding(.horizontal, 8).frame(height: 24)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .onSubmit { jots.addTask(draft); draft = "" }
        }
    }
}

// MARK: Tray

struct IslandTrayPage: View {
    let tray: TrayStore
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            IslandWidgetHeader(symbol: "tray.full.fill", title: "Tray",
                               trailing: tray.items.isEmpty ? nil : "\(tray.items.count)")
            if tray.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.down.doc").font(.system(size: 22)).foregroundStyle(.secondary)
                    Text("Drag files to the notch to keep them close").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    .foregroundStyle(targeted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary)))
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(tray.items) { item in
                            TrayItemView(item: item, tray: tray)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.never)
                .background(targeted ? RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.15)) : nil)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            IslandTrayDrop.accept(providers, into: tray)
        }
    }
}

enum IslandTrayDrop {
    @MainActor
    static func accept(_ providers: [NSItemProvider], into tray: TrayStore) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }
        for provider in fileProviders {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in tray.add([url]) }
            }
        }
        return true
    }
}

private struct TrayItemView: View {
    let item: TrayStore.Item
    let tray: TrayStore

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 40, height: 40)
            Text(item.name)
                .font(.system(size: 10))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 64)
        }
        .padding(4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { tray.open(item) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { tray.open(item) }
            Button("Show in Finder") { tray.reveal(item) }
            Divider()
            Button("Remove from Tray") { tray.remove(item) }
            Button("Clear Tray") { tray.clear() }
        }
        .help(item.name)
    }
}

// MARK: Nothing playing

struct IslandIdlePlayerPage: View {
    let environment: AppEnvironment

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.08))
                .frame(width: 52, height: 52)
                .overlay(Image(systemName: "music.note").font(.system(size: 20)).foregroundStyle(.secondary))
            VStack(alignment: .leading, spacing: 3) {
                Text("Nothing playing").font(.system(size: 14, weight: .bold))
                Text(environment.settings.preferredPlayer == .auto ? "Play starts your music"
                     : "Play starts \(environment.settings.preferredPlayer.displayName)")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { environment.nowPlaying.playPause() } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.12), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(MusicBarButtonStyle())
            .accessibilityLabel("Play")
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: Notice

struct IslandNoticeView: View {
    let notice: IslandNotice

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: notice.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(nsColor: notice.tint))
                .symbolEffect(.bounce, value: notice.id)
            VStack(alignment: .leading, spacing: 0) {
                Text(notice.title).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                if let detail = notice.detail {
                    Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
