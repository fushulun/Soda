//
//  CollectedPlaylistsScreen.swift
//  我收藏的歌单：列表 + 进详情 + 取消收藏
//

import SwiftUI

struct CollectedPlaylistsScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var selected: Playlist?

    private var playlists: [Playlist] { player.collectedPlaylists }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header

                    if playlists.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 0) {
                            ForEach(playlists) { playlist in
                                row(playlist)
                                Divider()
                                    .overlay(Soda.divider)
                                    .padding(.leading, 96)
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
        .fullScreenCover(item: $selected) { playlist in
            PlaylistDetailScreen(playlist: playlist)
        }
    }

    // MARK: 顶栏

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
            Text("收藏的歌单")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(playlists.isEmpty
                 ? "在发现页点歌单卡片上的 ♡，就会出现在这里"
                 : "共 \(playlists.count) 个 · 数据存在本地")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.stack")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有收藏的歌单")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("发现 → 推荐歌单 → 点进详情 → 收藏")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }

    // MARK: 行

    private func row(_ playlist: Playlist) -> some View {
        HStack(spacing: 10) {
            Button {
                selected = playlist
            } label: {
                HStack(spacing: 12) {
                    PlaylistArt(colors: playlist.colors,
                                symbol: playlist.symbol,
                                size: 64,
                                corner: 14,
                                playCount: nil)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.name)
                            .font(.soda(14.5, .semibold))
                            .foregroundStyle(Soda.textPrimary)
                            .lineLimit(1)
                        Text(playlist.subtitle)
                            .font(.soda(11.5))
                            .foregroundStyle(Soda.textTertiary)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill").font(.system(size: 8, weight: .bold))
                            Text(TimeFmt.count(playlist.playCount)).font(.soda(10, .medium))
                        }
                        .foregroundStyle(Soda.textTertiary.opacity(0.8))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                player.toggleCollectPlaylist(playlist)
            } label: {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Soda.like)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Soda.ink(0.05)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
    }
}
