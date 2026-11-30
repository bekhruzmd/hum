import AppKit
import EventKit
import Foundation
import Observation

// MARK: - Calendar

/// Today's upcoming events for the island's Calendar page. Reads calendar data only after an
/// explicit request from the user.
@Observable
@MainActor
final class CalendarStore {
    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: NSColor
    }

    enum Access: Equatable { case notAsked, granted, denied }

    private(set) var events: [Event] = []
    private(set) var access: Access = .notAsked
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?

    func start() {
        refreshAccess()
    }

    func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: access = .granted; reload(); observe()
        case .denied, .restricted, .writeOnly: access = .denied
        default: access = .notAsked
        }
    }

    func requestAccess() {
        refreshAccess()
        guard access == .notAsked else { return }
        Task {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
            if granted { reload(); observe() }
        }
    }

    private func observe() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        guard access == .granted else { return }
        let now = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: now) ?? now
        let predicate = store.predicateForEvents(withStart: Calendar.current.startOfDay(for: now), end: end, calendars: nil)
        events = store.events(matching: predicate)
            .filter { $0.endDate > now }
            .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
            .prefix(6)
            .map { Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event", start: $0.startDate,
                         end: $0.endDate, isAllDay: $0.isAllDay, color: $0.calendar?.color ?? .systemBlue) }
    }

    func openCalendar() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    static func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
    }
}

// MARK: - Timer

/// A countdown in the island, with a chime and a peek when it finishes.
@Observable
@MainActor
final class IslandTimerStore {
    private(set) var endDate: Date?
    private(set) var pausedRemaining: TimeInterval?
    private(set) var duration: TimeInterval = 5 * 60
    /// Called when the countdown reaches zero.
    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private var ticker: Timer?

    var isRunning: Bool { endDate != nil }
    var isActive: Bool { endDate != nil || pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let endDate { return max(0, endDate.timeIntervalSince(date)) }
        return pausedRemaining ?? duration
    }

    func setDuration(_ seconds: TimeInterval) {
        guard !isActive else { return }
        duration = min(max(60, seconds), 12 * 3600)
    }

    func start() {
        let length = pausedRemaining ?? duration
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(length)
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func pause() {
        guard let endDate else { return }
        pausedRemaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        ticker?.invalidate()
    }

    func reset() {
        endDate = nil
        pausedRemaining = nil
        ticker?.invalidate()
    }

    private func tick() {
        guard let endDate, endDate <= Date() else { return }
        reset()
        NSSound(named: "Glass")?.play()
        onFinish?()
    }

    nonisolated static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Notes and tasks

/// A scratch note and a short task list, kept in Application Support as JSON.
@Observable
@MainActor
final class JotStore {
    struct TaskItem: Codable, Identifiable, Equatable {
        var id = UUID()
        var title: String
        var done = false
    }

    private struct Saved: Codable {
        var note: String
        var tasks: [TaskItem]
    }

    var note: String = "" { didSet { scheduleSave() } }
    private(set) var tasks: [TaskItem] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let url: URL

    init(url: URL = JotStore.defaultURL) {
        self.url = url
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            note = saved.note
            tasks = saved.tasks
        }
    }

    nonisolated static var defaultURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hum", isDirectory: true)
        return folder.appendingPathComponent("IslandNotes.json")
    }

    func addTask(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        tasks.append(TaskItem(title: trimmed))
        scheduleSave()
    }

    func toggle(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].done.toggle()
        scheduleSave()
    }

    func remove(_ task: TaskItem) {
        tasks.removeAll { $0.id == task.id }
        scheduleSave()
    }

    func clearDone() {
        tasks.removeAll(where: \.done)
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard let self, !Task.isCancelled else { return }
            self.saveNow()
        }
    }

    func saveNow() {
        let saved = Saved(note: note, tasks: tasks)
        guard let data = try? JSONEncoder().encode(saved) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Tray

/// Files dropped on the notch, kept close at hand (as bookmarks, so moved files still resolve).
@Observable
@MainActor
final class TrayStore {
    struct Item: Identifiable, Equatable {
        let id: UUID
        let url: URL
        var name: String { url.lastPathComponent }
    }

    private(set) var items: [Item] = []
    @ObservationIgnored private let key = "islandTray"

    init() {
        let saved = UserDefaults.standard.array(forKey: key) as? [Data] ?? []
        items = saved.compactMap { data in
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: [.withoutUI], bookmarkDataIsStale: &stale),
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
            return Item(id: UUID(), url: url)
        }
    }

    func add(_ urls: [URL]) {
        for url in urls where !items.contains(where: { $0.url == url }) {
            items.append(Item(id: UUID(), url: url))
        }
        if items.count > 24 { items.removeFirst(items.count - 24) }
        save()
    }

    func remove(_ item: Item) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    func open(_ item: Item) { NSWorkspace.shared.open(item.url) }
    func reveal(_ item: Item) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }

    private func save() {
        let data = items.compactMap { try? $0.url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Notices

/// A short message the island shows for a moment (output switched, timer done, file kept).
struct IslandNotice: Equatable, Identifiable {
    let id = UUID()
    var symbol: String
    var title: String
    var detail: String?
    var tint: NSColor = .white
    /// A level (0…1) drawn as a bar, for volume and brightness.
    var level: Double? = nil
    /// Dragging the bar sets the level.
    var setLevel: ((Double) -> Void)? = nil

    static func == (a: IslandNotice, b: IslandNotice) -> Bool { a.id == b.id }
}
