//
//  ArtistScreen.swift
//  歌手主页
//

import SwiftUI

struct ArtistScreen: View {
    let profile: ArtistProfile

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var following = false
    @State private var showAllSongs = false

    private var visibleSongs: [Song] {
        showAllSongs ? profile.songs : Array(profile.songs.prefix(3))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    hero
                    actionRow
                    if !profile.songs.isEmpty { hotSongs }
                    if !profile.albums.isEmpty { works }
                    bioBlock
                    Color.clear.frame(height: 28)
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

    // MARK: 悬浮返回

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36, tint: .white) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "square.and.arrow.up", size: 36, tint: .white) {
                player.show(toast: "歌手主页链接已复制")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 头部

    private var hero: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { g in
                ZStack {
                    Circle()
                        .fill(profile.colors[0])
                        .frame(width: g.size.width * 1.2)
                        .blur(radius: 120)
                        .offset(x: -g.size.width * 0.15, y: -g.size.height * 0.25)
                        .opacity(0.55)
                    Circle()
                        .fill(profile.colors.count > 1 ? profile.colors[1] : profile.colors[0])
                        .frame(width: g.size.width * 0.9)
                        .blur(radius: 120)
                        .offset(x: g.size.width * 0.28, y: g.size.height * 0.2)
                        .opacity(0.4)
                    LinearGradient(colors: [.clear, Soda.bg], startPoint: .center, endPoint: .bottom)
                }
            }
            .frame(height: 320)

            VStack(spacing: 10) {
                AvatarCircle(name: profile.name, color: profile.colors[0], size: 104)
                    .shadow(color: profile.colors[0].opacity(0.5), radius: 26, y: 10)

                Text(profile.name)
                    .font(.soda(26, .bold))
                    .foregroundStyle(Soda.onArt)

                HStack(spacing: 8) {
                    Text("粉丝 \(TimeFmt.count(profile.fans))")
                    Text("·")
                    Text("单曲 \(profile.songs.count)")
                    if !profile.songs.isEmpty {
                        Text("·")
                        Text(profile.songs.first?.tags.first ?? "")
                    }
                }
                .font(.soda(11.5, .medium))
                .foregroundStyle(Soda.onArt.opacity(0.6))
                .padding(.bottom, 6)
            }
            .padding(.top, 88)
        }
        .frame(height: 400)
    }

    // MARK: 操作

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                guard let first = profile.songs.first else { return }
                player.play(first, queue: profile.songs)
                player.isPlayerPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    Text("播放热门").font(.soda(14, .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Capsule().fill(Soda.accent))
                .shadow(color: Soda.accent.opacity(0.35), radius: 14, y: 5)
            }
            .buttonStyle(BounceButtonStyle())

            Button {
                following.toggle()
                player.show(toast: following ? "已关注 \(profile.name)" : "已取消关注")
            } label: {
                Text(following ? "已关注" : "关注")
                    .font(.soda(14, .semibold))
                    .foregroundStyle(following ? Soda.ink(0.55) : .white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Soda.ink(0.10)))
                    .overlay(Capsule().strokeBorder(Soda.ink(0.08), lineWidth: 0.6))
            }
            .buttonStyle(BounceButtonStyle())

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    // MARK: 热门单曲

    private var hotSongs: some View {
        VStack(spacing: 0) {
            HStack {
                Text("热门单曲").font(.soda(16, .bold)).foregroundStyle(Soda.textPrimary)
                Spacer()
                if profile.songs.count > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showAllSongs.toggle() }
                    } label: {
                        HStack(spacing: 2) {
                            Text(showAllSongs ? "收起" : "全部 \(profile.songs.count) 首")
                            Image(systemName: showAllSongs ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .font(.soda(11.5, .medium))
                        .foregroundStyle(Soda.ink(0.4))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)

            ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
                SongRow(index: index + 1, song: song, queue: profile.songs, showCover: true)
            }
        }
        .padding(.bottom, 10)
    }

    // MARK: 作品

    private var works: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("参与的歌单")
                .font(.soda(16, .bold))
                .foregroundStyle(Soda.textPrimary)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(profile.albums) { pl in
                        VStack(alignment: .leading, spacing: 7) {
                            PlaylistArt(colors: pl.colors, symbol: pl.symbol, size: 128, corner: 16)
                            Text(pl.name)
                                .font(.soda(12.5, .semibold))
                                .foregroundStyle(Soda.textPrimary)
                                .lineLimit(1)
                                .frame(width: 128, alignment: .leading)
                            Text(pl.subtitle)
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.ink(0.35))
                                .lineLimit(1)
                                .frame(width: 128, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 20)
    }

    // MARK: 简介

    private var bioBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("歌手简介")
                .font(.soda(12, .semibold))
                .foregroundStyle(Soda.ink(0.35))
            Text(profile.bio)
                .font(.soda(13.5))
                .foregroundStyle(Soda.ink(0.7))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
    }
}
