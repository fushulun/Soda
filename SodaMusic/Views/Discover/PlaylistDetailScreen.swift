//
//  PlaylistDetailScreen.swift
//  歌单详情页
//

import SwiftUI

struct PlaylistDetailScreen: View {
    let playlist: Playlist

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var sortByDuration = false

    private var liked: Bool { player.collectedPlaylistIDs.contains(playlist.id) }

    private var songs: [Song] {
        sortByDuration
            ? playlist.songs.sorted { $0.duration < $1.duration }
            : playlist.songs
    }

    private var totalDuration: TimeInterval {
        songs.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    hero
                    actionRow
                    introBlock
                    songList
                    Color.clear.frame(height: 24)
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
    }

    // MARK: 顶部悬浮条

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36, tint: .white) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "square.and.arrow.up", size: 36, tint: .white) {
                player.show(toast: "歌单链接已复制")
            }
            GlassCircleButton(icon: "ellipsis", size: 36, tint: .white) {
                player.show(toast: "更多操作")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 头部

    private var hero: some View {
        ZStack(alignment: .bottom) {
            // 背景：歌单配色 + 大模糊
            GeometryReader { g in
                ZStack {
                    LinearGradient(colors: playlist.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                        .opacity(0.55)
                        .blur(radius: 1)
                    Circle()
                        .fill(playlist.colors[0])
                        .frame(width: g.size.width * 1.1)
                        .blur(radius: 110)
                        .offset(x: -g.size.width * 0.2, y: -g.size.height * 0.3)
                        .opacity(0.5)
                    LinearGradient(colors: [.clear, Soda.bg], startPoint: .center, endPoint: .bottom)
                }
            }
            .frame(height: 300)

            VStack(spacing: 12) {
                PlaylistArt(colors: playlist.colors, symbol: playlist.symbol,
                            size: 156, corner: 22)
                    .shadow(color: playlist.colors[0].opacity(0.5), radius: 30, y: 14)

                VStack(spacing: 6) {
                    Text(playlist.name)
                        .font(.soda(24, .bold))
                        .foregroundStyle(Soda.onArt)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 6) {
                        AvatarCircle(name: "汽水", color: playlist.colors[1], size: 18, ring: false)
                        Text("汽水音乐 · 官方歌单")
                            .font(.soda(11.5, .medium))
                            .foregroundStyle(Soda.onArt.opacity(0.75))
                    }

                    Text("\(songs.count) 首 · \(TimeFmt.count(playlist.playCount))次播放 · \(totalText)")
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.ink(0.35))
                }
                .padding(.bottom, 8)
            }
            .padding(.top, 96)
        }
        .frame(height: 400)
    }

    private var totalText: String {
        let minutes = Int(totalDuration) / 60
        return "\(minutes) 分钟"
    }

    // MARK: 操作区

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                guard let first = songs.first else { return }
                player.play(first, queue: songs)
                player.isPlayerPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    Text("播放全部").font(.soda(14, .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(Capsule().fill(Soda.accent))
                .shadow(color: Soda.accent.opacity(0.35), radius: 14, y: 5)
            }
            .buttonStyle(BounceButtonStyle())

            circleAction(icon: liked ? "heart.fill" : "heart",
                         tint: liked ? Soda.like : Soda.ink(0.9)) {
                player.toggleCollectPlaylist(playlist)
            }

            circleAction(icon: "text.badge.plus") {
                player.enqueue(contentsOf: songs)
            }

            circleAction(icon: sortByDuration ? "arrow.up.arrow.down.circle.fill" : "arrow.up.arrow.down.circle",
                         tint: sortByDuration ? Soda.accent : Soda.ink(0.9)) {
                sortByDuration.toggle()
                player.show(toast: sortByDuration ? "按时长排序" : "恢复歌单顺序")
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    private func circleAction(icon: String, tint: Color = Soda.ink(0.9), action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Soda.ink(0.09)))
                .overlay(Circle().strokeBorder(Soda.ink(0.07), lineWidth: 0.6))
        }
        .buttonStyle(BounceButtonStyle())
    }

    // MARK: 简介

    private var introBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("歌单介绍")
                .font(.soda(12, .semibold))
                .foregroundStyle(Soda.ink(0.35))
            Text(playlist.intro)
                .font(.soda(13.5))
                .foregroundStyle(Soda.ink(0.72))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    // MARK: 歌曲列表

    private var songList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("歌曲").font(.soda(15, .bold)).foregroundStyle(Soda.textPrimary)
                Text("\(songs.count)").font(.soda(12, .medium)).foregroundStyle(Soda.ink(0.3))
                Spacer()
                Text(sortByDuration ? "按时长" : "默认顺序")
                    .font(.soda(11, .medium))
                    .foregroundStyle(Soda.ink(0.3))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                SongRow(index: index + 1, song: song, queue: songs)
                if index < songs.count - 1 {
                    Divider()
                        .overlay(Soda.divider)
                        .padding(.leading, 58)
                }
            }
        }
    }
}

// MARK: - 歌曲行（歌单/歌手页共用）

struct SongRow: View {
    let index: Int
    let song: Song
    let queue: [Song]
    var showCover: Bool = false

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var linkCache = LinkCache.shared
    @State private var showAddToPlaylist = false

    private var isCurrent: Bool { player.isCurrent(song) }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                if isCurrent {
                    player.toggle()
                } else {
                    player.play(song, queue: queue)
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        if isCurrent {
                            PlayingBars(active: player.isPlaying, height: 13)
                        } else {
                            Text("\(index)")
                                .font(.soda(13, .bold))
                                .monospacedDigit()
                                .foregroundStyle(Soda.ink(0.28))
                        }
                    }
                    .frame(width: 22)

                    if showCover {
                        CoverArt(song: song, size: 44, corner: 11, showSymbol: true)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(song.title)
                                .font(.soda(14.5, .semibold))
                                .foregroundStyle(isCurrent ? Soda.accent : .white)
                                .lineLimit(1)

                            if linkCache.link(for: song.id) != nil {
                                Image(systemName: "link")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(Soda.accent.opacity(0.75))
                            }
                        }
                        HStack(spacing: 6) {
                            Text(song.artist)
                                .font(.soda(11.5))
                                .foregroundStyle(Soda.ink(0.4))
                            if let tag = song.tags.first {
                                Text("· \(tag)")
                                    .font(.soda(11))
                                    .foregroundStyle(Soda.ink(0.22))
                            }
                        }
                    }

                    Spacer(minLength: 6)

                    Text(TimeFmt.mmss(song.duration))
                        .font(.soda(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Soda.ink(0.28))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(BounceButtonStyle())

            Menu {
                Button {
                    showAddToPlaylist = true
                } label: {
                    Label("加入歌单", systemImage: "text.badge.plus")
                }

                Button {
                    player.enqueue(song)
                } label: {
                    Label("加入播放队列", systemImage: "arrow.down.to.line")
                }

                Button {
                    player.toggleLike(song)
                } label: {
                    Label(player.likedIDs.contains(song.id) ? "取消喜欢" : "喜欢",
                          systemImage: "heart")
                }

            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Soda.ink(0.3))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistSheet(songID: song.id)
                .environmentObject(player)
                .presentationDetents([.fraction(0.5), .large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
    }
}
