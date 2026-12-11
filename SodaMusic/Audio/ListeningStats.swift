//
//  ListeningStats.swift
//  收听统计：每天听多久、最常听什么
//
//  计时方式：一个 5 秒的心跳，只在「正在播放 + 有当前歌」时累加。
//  不用系统播放时长（拿不到），也不用 elapsed 差值（seek/切歌会乱），
//  心跳法最笨但最稳。
//

import Foundation
import Combine

@MainActor
final class ListeningStats: ObservableObject {

    static let shared = ListeningStats()

    @Published private(set) var todaySeconds: Double = 0
    @Published private(set) var weekSeconds: Double = 0
    @Published private(set) var streakDays: Int = 0

    private struct Snapshot: Codable {
        var daily: [String: Double] = [:]
        var perSong: [String: Double] = [:]
        var perArtist: [String: Double] = [:]
    }

    private var snapshot = Snapshot()
    private var ticker: Timer?
    private var ticksSinceSave = 0
    private weak var player: AudioPlayerManager?

    private let key = "soda.listeningStats.v1"
    private let step: Double = 5

    private init() { load() }

    // MARK: - 计时

    func bind(to player: AudioPlayerManager) {
        guard self.player == nil else { return }
        self.player = player
        startTicker()
        refreshDerived()
    }

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: step, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let player, player.isPlaying, let song = player.currentSong else { return }

        let today = Self.dayKey(Date())
        snapshot.daily[today, default: 0] += step
        snapshot.perSong[song.id, default: 0] += step
        if !song.artist.isEmpty {
            snapshot.perArtist[song.artist, default: 0] += step
        }

        todaySeconds = snapshot.daily[today] ?? 0
        weekSeconds = weekTotal()

        ticksSinceSave += 1
        if ticksSinceSave >= 6 {          // 30 秒落一次盘，别每 5 秒写一次
            ticksSinceSave = 0
            save()
        }
    }

    func flush() {
        save()
    }

    // MARK: - 查询

    /// 最近 7 天（含今天），从旧到新
    func lastSevenDays() -> [(date: Date, seconds: Double)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return (date, snapshot.daily[Self.dayKey(date)] ?? 0)
        }
    }

    func topSongs(_ allSongs: [Song], limit: Int = 5) -> [(song: Song, seconds: Double)] {
        let map = Dictionary(allSongs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return snapshot.perSong
            .compactMap { id, seconds -> (Song, Double)? in
                guard let song = map[id], seconds >= 5 else { return nil }
                return (song, seconds)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map { $0 }
    }

    func topArtists(limit: Int = 5) -> [(name: String, seconds: Double)] {
        snapshot.perArtist
            .filter { $0.value >= 5 }
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .map { ($0.key, $0.value) }
    }

    var totalSeconds: Double {
        snapshot.daily.values.reduce(0, +)
    }

    private func weekTotal() -> Double {
        lastSevenDays().reduce(0) { $0 + $1.seconds }
    }

    private func refreshDerived() {
        todaySeconds = snapshot.daily[Self.dayKey(Date())] ?? 0
        weekSeconds = weekTotal()
        streakDays = computeStreak()
    }

    /// 连续有收听记录的天数（今天没听就从昨天开始算）
    private func computeStreak() -> Int {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: Date())
        if (snapshot.daily[Self.dayKey(day)] ?? 0) < 60 {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }

        var streak = 0
        while true {
            let seconds = snapshot.daily[Self.dayKey(day)] ?? 0
            guard seconds >= 60 else { break }
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
            if streak > 365 { break }
        }
        return streak
    }

    // MARK: - 持久化

    static func dayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
        refreshDerived()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        snapshot = saved
        refreshDerived()
    }

    func resetAll() {
        snapshot = Snapshot()
        save()
    }
}

// MARK: - 格式化

enum DurationFmt {
    /// 3725 → 1 小时 2 分；95 → 1 分
    static func human(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        if total < 60 { return "\(total) 秒" }
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分" : "\(hours) 小时"
        }
        return "\(minutes) 分"
    }

    static func compact(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        if total < 60 { return "\(total)s" }
        if total < 3600 { return "\(total / 60)m" }
        return String(format: "%.1fh", Double(total) / 3600)
    }
}
