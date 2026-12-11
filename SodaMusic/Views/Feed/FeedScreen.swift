//
//  FeedScreen.swift
//  首页 · 沉浸式竖滑切歌（汽水音乐的核心交互）
//  ScrollView + .scrollTargetBehavior(.paging) 实现整屏翻页，比 TabView 更好控。
//

import SwiftUI

struct FeedScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @State private var pageID: String?
    @State private var commentingSong: Song?
    @State private var route: FeedRoute?

    /// 搜索 / 歌手页都走同一个 fullScreenCover，避免多个 cover 抢同一个 view
    enum FeedRoute: Identifiable {
        case search
        case artist(ArtistProfile)

        var id: String {
            switch self {
            case .search:               return "search"
            case .artist(let profile):  return "artist-\(profile.id)"
            }
        }
    }

    private let songs = MockData.songs

    var body: some View {
        GeometryReader { proxy in
            let reported = proxy.safeAreaInsets.top
            let topInset: CGFloat = reported > 0 ? reported : 44

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(songs) { song in
                        SongPageView(
                            song: song,
                            topInset: topInset,
                            onComment: { commentingSong = song },
                            onOpenPlayer: { player.isPlayerPresented = true },
                            onSearch: { route = .search },
                            onOpenArtist: { route = .artist(MockData.artist(named: song.artist)) }
                        )
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .id(song.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $pageID)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .onAppear {
            if player.currentSong == nil {
                pageID = songs.first?.id
                if let first = songs.first { player.play(first, queue: songs) }
            } else {
                pageID = player.currentSong?.id
            }
        }
        .onChange(of: pageID) { _, newValue in
            guard let id = newValue,
                  let song = songs.first(where: { $0.id == id }) else { return }
            if player.currentSong?.id != song.id {
                player.play(song, queue: songs)
            }
        }
        .sheet(item: $commentingSong) { song in
            CommentsSheet(song: song)
                .presentationDetents([.fraction(0.72), .large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .fullScreenCover(item: $route) { r in
            switch r {
            case .search:
                SearchScreen()
            case .artist(let profile):
                ArtistScreen(profile: profile)
            }
        }
    }
}

// MARK: - 单页

struct SongPageView: View {
    let song: Song
    var topInset: CGFloat = 44
    var onComment: () -> Void
    var onOpenPlayer: () -> Void
    var onSearch: () -> Void
    var onOpenArtist: () -> Void

    @EnvironmentObject private var player: AudioPlayerManager
    @State private var heartBurst = false

    private var isCurrent: Bool { player.isCurrent(song) }
    private var isPlayingThis: Bool { isCurrent && player.isPlaying }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let coverSize = min(w * 0.74, 360)

            ZStack {
                AuroraBackground(colors: song.cover)

                // 大封面
                CoverArt(song: song, size: coverSize, corner: 30)
                    .shadow(color: song.cover[0].opacity(0.55), radius: 55, y: 24)
                    .overlay(alignment: .bottomTrailing) { vinylPeek }
                    .scaleEffect(isPlayingThis ? 1 : 0.955)
                    .offset(y: -h * 0.045)
                    .gesture(
                        TapGesture(count: 2).onEnded { burstHeart() }
                            .exclusively(before: TapGesture().onEnded { onOpenPlayer() })
                    )
                    .animation(.spring(response: 0.55, dampingFraction: 0.82), value: isPlayingThis)

                // 双击爱心
                Image(systemName: "heart.fill")
                    .font(.system(size: 96, weight: .bold))
                    .foregroundStyle(Soda.like)
                    .shadow(color: Soda.like.opacity(0.7), radius: 24)
                    .scaleEffect(heartBurst ? 1 : 0.4)
                    .opacity(heartBurst ? 1 : 0)
                    .offset(y: -h * 0.045)
                    .allowsHitTesting(false)

                // 顶栏
                VStack {
                    topBar
                    Spacer()
                }

                // 右侧互动栏
                HStack {
                    Spacer()
                    rail
                        .padding(.trailing, 10)
                }
                .padding(.bottom, 168)
                .frame(maxHeight: .infinity, alignment: .bottom)

                // 底部信息 + 控制
                VStack {
                    Spacer()
                    bottomInfo(width: w)
                }
            }
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 18) {
                Text("关注")
                    .font(.soda(16, .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                ZStack(alignment: .bottom) {
                    Text("推荐")
                        .font(.soda(17, .bold))
                        .foregroundStyle(.white)
                    Capsule()
                        .fill(Soda.accent)
                        .frame(width: 16, height: 3)
                        .offset(y: 7)
                }
            }

            Spacer()

            GlassCircleButton(icon: "magnifyingglass", size: 34, tint: .white, action: onSearch)
            GlassCircleButton(icon: "bell", size: 34, tint: .white) {
                player.show(toast: "没有新消息")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, topInset + 6)
        .background(
            LinearGradient(colors: [.black.opacity(0.45), .clear],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        )
    }

    // MARK: 右侧互动栏

    private var rail: some View {
        VStack(spacing: 20) {
            // 作者头像 + 关注
            ZStack(alignment: .bottom) {
                AvatarCircle(name: song.artist, color: song.cover[0], size: 46)
                Circle()
                    .fill(Soda.accent)
                    .frame(width: 19, height: 19)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.black)
                    )
                    .offset(y: 8)
            }
            .padding(.bottom, 6)
            .onTapGesture { onOpenArtist() }

            RailButton(
                icon: "heart",
                activeIcon: "heart.fill",
                active: player.likedIDs.contains(song.id),
                count: player.likeCount(for: song),
                tint: Soda.like
            ) {
                player.toggleLike(song)
            }

            RailButton(icon: "ellipsis.bubble", count: song.commentBase, action: onComment)

            RailButton(
                icon: "bookmark",
                activeIcon: "bookmark.fill",
                active: player.collectedIDs.contains(song.id),
                count: 2_140,
                tint: Soda.star
            ) {
                player.toggleCollect(song)
            }

            RailButton(icon: "arrowshape.turn.up.right", count: song.shareBase) {
                player.share(song)
            }

            RailButton(icon: "opticaldisc.fill", label: "唱片") {
                onOpenPlayer()
            }
        }
    }

    // MARK: 底部

    private func bottomInfo(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(song.tags, id: \.self) { TagPill(text: $0) }
            }

            Text(song.title)
                .font(.soda(28, .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .shadow(color: .black.opacity(0.35), radius: 10, y: 2)

            HStack(spacing: 6) {
                Text(song.artist)
                    .font(.soda(14, .semibold))
                    .foregroundStyle(.white.opacity(0.86))
                Text("·")
                    .foregroundStyle(.white.opacity(0.35))
                Text(song.album)
                    .font(.soda(13, .regular))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }

            VStack(spacing: 0) {
                SodaProgressBar(progress: player.progress(for: song)) { f in
                    player.seek(toFraction: f)
                }
                HStack {
                    Text(isCurrent ? player.elapsedText : "00:00")
                        .font(.soda(10.5, .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    Text(TimeFmt.mmss(song.duration))
                        .font(.soda(10.5, .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.top, 2)

            HStack(spacing: 0) {
                Button {
                    player.cycleRepeatMode()
                } label: {
                    Image(systemName: player.repeatMode.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(player.repeatMode == .list ? .white.opacity(0.6) : Soda.accent)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(BounceButtonStyle())

                Spacer()

                Button { player.previous() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 44)
                }
                .buttonStyle(BounceButtonStyle())

                Button {
                    player.toggle(song)
                } label: {
                    ZStack {
                        Circle()
                            .fill(Soda.accent)
                            .frame(width: 56, height: 56)
                            .shadow(color: Soda.accent.opacity(0.45), radius: 16, y: 4)
                        Image(systemName: isPlayingThis ? "pause.fill" : "play.fill")
                            .font(.system(size: 21, weight: .heavy))
                            .foregroundStyle(.black)
                            .offset(x: isPlayingThis ? 0 : 1.5)
                    }
                }
                .buttonStyle(BounceButtonStyle())
                .padding(.horizontal, 14)

                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 44)
                }
                .buttonStyle(BounceButtonStyle())

                Spacer()

                Button { onOpenPlayer() } label: {
                    Image(systemName: "text.quote")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 118)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        )
    }

    // MARK: 小唱片

    private var vinylPeek: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0x232323), .black],
                                     center: .center, startRadius: 2, endRadius: 40))
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .strokeBorder(.white.opacity(0.06), lineWidth: 0.8)
                    .padding(CGFloat(i) * 7 + 6)
            }
            Circle()
                .fill(LinearGradient(colors: song.cover, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 34, height: 34)
            Circle()
                .fill(.black)
                .frame(width: 7, height: 7)
        }
        .frame(width: 76, height: 76)
        .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .spinning(isPlayingThis)
        .offset(x: 24, y: 22)
    }

    // MARK: 双击点赞

    private func burstHeart() {
        if !player.likedIDs.contains(song.id) { player.toggleLike(song) }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.55)) {
            heartBurst = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            withAnimation(.easeOut(duration: 0.35)) { heartBurst = false }
        }
    }
}
