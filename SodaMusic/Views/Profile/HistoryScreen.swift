//
//  HistoryScreen.swift
//  播放历史：按 今天 / 昨天 / 更早 分组，数据来自落盘的 recentSongIDs + recentAt
//

import SwiftUI

struct HistoryScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var confirmClear = false

    private var allSongs: [Song] { player.recentSongs }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    summary

                    if allSongs.isEmpty {
                        emptyState
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(HistoryGroup.allCases) { group in
                                let songs = player.recentSongs(in: group)
                                if !songs.isEmpty {
                                    groupHeader(group.title, count: songs.count)
                                    ForEach(songs) { song in
                                        row(song)
                                        Divider()
                                            .overlay(Soda.divider)
                                            .padding(.leading, 68)
                                    }
                                }
                            }
                        }
                        .padding(.top, 2)
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .safeAreaInset(edge: .bottom) {
            if player.currentSong != nil {
                MiniPlayerBar()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4)
            }
        }
        .alert("清空播放历史？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { player.clearHistory() }
        } message: {
            Text("只清本地记录，不影响收藏。")
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            if !allSongs.isEmpty {
                GlassCircleButton(icon: "trash", size: 36) { confirmClear = true }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 概览

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("播放历史")
                    .font(.soda(26, .bold))
                    .foregroundStyle(Soda.textPrimary)
                Text("共 \(allSongs.count) 首 · 最多保留 30 首")
                    .font(.soda(11.5, .medium))
                    .foregroundStyle(Soda.ink(0.35))
            }

            if !allSongs.isEmpty {
                Button {
                    guard let first = allSongs.first else { return }
                    player.play(first, queue: allSongs)
                    player.isPlayerPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                        Text("播放全部").font(.soda(13.5, .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.accent))
                    .shadow(color: Soda.accent.opacity(0.32), radius: 12, y: 4)
                }
                .buttonStyle(BounceButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Soda.ink(0.2))
            Text("还没有播放记录")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.ink(0.45))
            Text("听过一首之后，这里就会按天记下来")
                .font(.soda(11.5))
                .foregroundStyle(Soda.ink(0.28))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    // MARK: 分组标题

    private func groupHeader(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.soda(14, .bold))
                .foregroundStyle(Soda.ink(0.85))
            Text("\(count)")
                .font(.soda(11, .medium))
                .foregroundStyle(Soda.ink(0.25))
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    // MARK: 行

    private func row(_ song: Song) -> some View {
        Button {
            if player.isCurrent(song) {
                player.toggle()
            } else {
                player.play(song, queue: allSongs)
            }
        } label: {
            HStack(spacing: 12) {
                CoverArt(song: song, size: 48, corner: 12, showSymbol: true)
                    .opacity(player.isCurrent(song) ? 1 : 0.92)

                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title)
                        .font(.soda(14.5, .semibold))
                        .foregroundStyle(player.isCurrent(song) ? Soda.accent : .white)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(song.artist)
                            .font(.soda(11.5))
                            .foregroundStyle(Soda.ink(0.4))
                        Text("·")
                            .foregroundStyle(Soda.ink(0.2))
                        Text(player.lastPlayedText(for: song))
                            .font(.soda(11))
                            .foregroundStyle(Soda.ink(0.28))
                    }
                }

                Spacer(minLength: 6)

                if player.isCurrent(song) {
                    PlayingBars(active: player.isPlaying, height: 13)
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Soda.ink(0.25))
                        .frame(width: 22)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(BounceButtonStyle())
    }
}
