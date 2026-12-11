//
//  StatsScreen.swift
//  收听统计：本周时长、7 天柱状图、最常听
//

import SwiftUI

struct StatsScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var stats = ListeningStats.shared
    @Environment(\.dismiss) private var dismiss

    private var days: [(date: Date, seconds: Double)] { stats.lastSevenDays() }
    private var maxDay: Double { max(60, days.map(\.seconds).max() ?? 0) }

    private var topSongs: [(song: Song, seconds: Double)] { stats.topSongs(player.allSongs) }
    private var topArtists: [(name: String, seconds: Double)] { stats.topArtists() }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    weekCard
                    chartCard

                    if !topSongs.isEmpty {
                        songSection
                    }
                    if !topArtists.isEmpty {
                        artistSection
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .task { stats.flush() }
    }

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("收听统计")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(stats.totalSeconds > 0
                 ? "累计 \(DurationFmt.human(stats.totalSeconds)) · 连续 \(stats.streakDays) 天"
                 : "开始播放后这里会有数据")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    // MARK: 本周

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("最近 7 天")
                .font(.soda(11.5, .semibold))
                .foregroundStyle(Soda.textTertiary)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(DurationFmt.human(stats.weekSeconds))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Soda.textPrimary)
                Text("今天 \(DurationFmt.human(stats.todaySeconds))")
                    .font(.soda(11))
                    .foregroundStyle(Soda.textTertiary)
                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: 柱状图

    private var chartCard: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, item in
                dayBar(item.date, item.seconds)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .frame(height: 150, alignment: .bottom)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private func dayBar(_ date: Date, _ seconds: Double) -> some View {
        let ratio = maxDay > 0 ? seconds / maxDay : 0
        let isToday = Calendar.current.isDateInToday(date)
        let weekday = Self.weekdayLabel(date)

        return VStack(spacing: 6) {
            Text(seconds > 0 ? DurationFmt.compact(seconds) : "")
                .font(.soda(8.5, .medium))
                .foregroundStyle(Soda.textTertiary.opacity(0.8))
                .monospacedDigit()

            Capsule()
                .fill(isToday ? Soda.accent : Soda.accent.opacity(0.35))
                .frame(height: max(4, 78 * ratio))

            Text(weekday)
                .font(.soda(9.5, .medium))
                .foregroundStyle(isToday ? Soda.accent : Soda.textTertiary.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
    }

    private static func weekdayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "E"
        return formatter.string(from: date).replacingOccurrences(of: "周", with: "")
    }

    // MARK: 最常听

    private var songSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("最常听")
                .font(.soda(13, .bold))
                .foregroundStyle(Soda.textPrimary)
                .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(topSongs.enumerated()), id: \.element.song.id) { index, entry in
                    Button {
                        player.play(entry.song, queue: topSongs.map(\.song))
                        player.isPlayerPresented = true
                    } label: {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(index < 3 ? Soda.accent : Soda.textTertiary)
                                .frame(width: 18)

                            CoverArt(song: entry.song, size: 40, corner: 10, showSymbol: true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.song.title)
                                    .font(.soda(13, .semibold))
                                    .foregroundStyle(Soda.textPrimary)
                                    .lineLimit(1)
                                Text(entry.song.artist)
                                    .font(.soda(10.5))
                                    .foregroundStyle(Soda.textTertiary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 6)

                            Text(DurationFmt.compact(entry.seconds))
                                .font(.soda(11, .medium))
                                .monospacedDigit()
                                .foregroundStyle(Soda.textTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if entry.song.id != topSongs.last?.song.id {
                        Divider().overlay(Soda.divider).padding(.leading, 82)
                    }
                }
            }
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
            )
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 18)
    }

    private var artistSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("最常听的歌手")
                .font(.soda(13, .bold))
                .foregroundStyle(Soda.textPrimary)
                .padding(.horizontal, 20)

            VStack(spacing: 8) {
                ForEach(topArtists, id: \.name) { entry in
                    HStack(spacing: 10) {
                        Text(entry.name)
                            .font(.soda(12.5, .semibold))
                            .foregroundStyle(Soda.textPrimary)
                            .lineLimit(1)
                            .frame(width: 96, alignment: .leading)

                        GeometryReader { geo in
                            let maxSeconds = topArtists.first?.seconds ?? 1
                            Capsule()
                                .fill(Soda.accent.opacity(0.55))
                                .frame(width: max(8, geo.size.width * (entry.seconds / maxSeconds)))
                        }
                        .frame(height: 7)

                        Text(DurationFmt.compact(entry.seconds))
                            .font(.soda(10.5, .medium))
                            .monospacedDigit()
                            .foregroundStyle(Soda.textTertiary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            .padding(14)
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
            )
            .padding(.horizontal, 20)
        }
    }
}
