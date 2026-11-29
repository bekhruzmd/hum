import SwiftData
import SwiftUI

/// What you've been listening to: this week's recap and the latest plays, all kept on this Mac.
struct DiarySettingsPage: View {
    let environment: AppEnvironment
    @State private var plays: [Play] = []

    var body: some View {
        SettingsPageScaffold(page: .diary) {
            let recap = DiaryRecap(plays: plays, now: Date())
            Section("This week") {
                HStack(spacing: 24) {
                    stat("\(recap.minutes)", "minutes")
                    stat("\(recap.playCount)", "plays")
                    stat("\(recap.topArtists.count)", "artists")
                }
                .padding(.vertical, 4)
                if recap.playCount == 0 {
                    Text("Play some music: songs you listen to for 30 seconds (or half their length) show up here.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !recap.topSongs.isEmpty {
                Section("Top songs this week") {
                    ForEach(Array(recap.topSongs.enumerated()), id: \.offset) { rank, song in
                        row(rank + 1, song.title, song.artist, "\(song.count)×")
                    }
                }
                Section("Top artists this week") {
                    ForEach(Array(recap.topArtists.enumerated()), id: \.offset) { rank, artist in
                        row(rank + 1, artist.name, nil, "\(artist.minutes) min")
                    }
                }
            }
            Section("Recently played") {
                if plays.isEmpty {
                    Text("Nothing yet.").foregroundStyle(.secondary)
                }
                ForEach(plays.prefix(25), id: \.persistentModelID) { play in
                    LabeledContent {
                        Text(play.startedAt.formatted(.relative(presentation: .named))).foregroundStyle(.secondary)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(play.title).lineLimit(1)
                            Text(play.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            Section {
                Text("The diary never leaves your Mac.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard let container = environment.diary.container else { return }
        var descriptor = FetchDescriptor<Play>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = 2000
        plays = (try? ModelContext(container).fetch(descriptor)) ?? []
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func row(_ rank: Int, _ title: String, _ subtitle: String?, _ trailing: String) -> some View {
        HStack(spacing: 10) {
            Text("\(rank)").font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            Text(trailing).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

/// The last seven days of plays, summed up.
struct DiaryRecap {
    struct Song: Equatable { let title: String; let artist: String; let count: Int }
    struct Artist: Equatable { let name: String; let minutes: Int }

    let minutes: Int
    let playCount: Int
    let topSongs: [Song]
    let topArtists: [Artist]

    init(plays: [Play], now: Date) {
        let week = plays.filter { now.timeIntervalSince($0.startedAt) < 7 * 24 * 3600 }
        self.init(entries: week.map { ($0.title, $0.artist, $0.secondsListened) })
    }

    init(entries: [(title: String, artist: String, seconds: TimeInterval)]) {
        playCount = entries.count
        minutes = Int((entries.reduce(0) { $0 + $1.seconds } / 60).rounded())
        var songs: [String: (String, String, Int)] = [:]
        var artists: [String: TimeInterval] = [:]
        for entry in entries {
            let key = entry.title + "\u{1F}" + entry.artist
            songs[key, default: (entry.title, entry.artist, 0)].2 += 1
            artists[entry.artist, default: 0] += entry.seconds
        }
        topSongs = songs.values.sorted { ($0.2, $1.0) > ($1.2, $0.0) }.prefix(5).map { Song(title: $0.0, artist: $0.1, count: $0.2) }
        topArtists = artists.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5)
            .map { Artist(name: $0.key, minutes: Int(($0.value / 60).rounded())) }
    }
}
