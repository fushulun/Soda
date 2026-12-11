//
//  SearchScreen.swift
//  发现 / 搜索页
//

import SwiftUI

struct SearchScreen: View {
    /// true = 从首页弹出来的搜索（带"取消"）；false = 底部"发现"标签页
    var isModal: Bool = true

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""
    @State private var selectedPlaylist: Playlist?
    @FocusState private var focused: Bool

    // MARK: 在线搜索（MusicFree 插件）
    @ObservedObject private var mfEngine = MusicFreeEngine.shared
    @State private var onlineResults: [MusicFreeEngine.MFSearchHit] = []
    @State private var onlinePlugin: MFPlugin?
    @State private var onlineState: OnlineState = .idle
    @State private var onlineError: String?
    @State private var playingID: String?
    @State private var addToPlaylistMusic: MFMusic?
    @State private var addToPlaylistPluginID: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var showPlatformSearch = false

    enum OnlineState { case idle, searching, done, failed }

    private var songs: [Song] { player.allSongs }

    /// 平台搜歌入口：搜真歌（网易/QQ/酷狗），不依赖音源有没有 search
    private var platformEntry: some View {
        Button {
            showPlatformSearch = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Soda.brandGradient)
                        .frame(width: 32, height: 32)
                    Image(systemName: "globe.asia.australia")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.7))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("平台搜歌")
                        .font(.soda(13, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("搜网易 / QQ / 酷狗的真歌，直接播")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Soda.textTertiary)
            }
            .padding(12)
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
            )
            .padding(.horizontal, 20)
        }
        .buttonStyle(.plain)
    }

    private var results: [Song] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return songs.filter {
            $0.title.localizedCaseInsensitiveContains(q)
            || $0.artist.localizedCaseInsensitiveContains(q)
            || $0.album.localizedCaseInsensitiveContains(q)
            || $0.tags.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    var body: some View {
        ZStack {
            Soda.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                searchBar

                ScrollView(.vertical, showsIndicators: false) {
                    platformEntry
                        .padding(.top, 4)
                        .padding(.bottom, 12)

                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        discoverBody
                    } else {
                        resultBody
                    }
                }
            }
        }
        .onAppear {
            guard isModal else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
        .onChange(of: query) { _, newValue in
            scheduleOnlineSearch(newValue)
        }
        .sheet(isPresented: $showPlatformSearch) {
            PlatformSearchScreen(keyword: query.trimmingCharacters(in: .whitespaces))
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .sheet(item: $addToPlaylistMusic) { music in
            AddToPlaylistSheet(songID: MFBridge.songID(for: music))
                .environmentObject(player)
                .presentationDetents([.fraction(0.5), .large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
                .onAppear { _ = MFBridge.register(music, pluginID: addToPlaylistPluginID ?? onlinePlugin?.id) }
        }
        .onDisappear { searchTask?.cancel() }
        .fullScreenCover(item: $selectedPlaylist) { pl in
            PlaylistDetailScreen(playlist: pl)
        }
    }

    // MARK: 搜索框

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Soda.ink(0.45))

                TextField("搜索歌曲、歌手、歌单", text: $query)
                    .font(.soda(14.5))
                    .foregroundStyle(Soda.textPrimary)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Soda.ink(0.35))
                    }
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(Capsule().fill(Soda.ink(0.08)))
            .overlay(Capsule().strokeBorder(Soda.ink(0.07), lineWidth: 0.6))

            Button("取消") { dismiss() }
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.ink(0.7))
                .opacity(isModal ? 1 : 0)
                .disabled(!isModal)
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    // MARK: 发现首页

    private var discoverBody: some View {
        VStack(alignment: .leading, spacing: 26) {
            // 热门搜索
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "热门搜索", subtitle: "刚刚更新", trailing: nil)
                FlowLayout(spacing: 8, lineSpacing: 9) {
                    ForEach(MockData.hotSearch, id: \.self) { word in
                        Button {
                            query = word
                        } label: {
                            Text(word)
                                .font(.soda(13, .medium))
                                .foregroundStyle(Soda.ink(0.85))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Soda.ink(0.08)))
                                .overlay(Capsule().strokeBorder(Soda.ink(0.07), lineWidth: 0.6))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }

            // 推荐歌单
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "推荐歌单", subtitle: "根据你的口味")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                          spacing: 16) {
                    ForEach(MockData.playlists) { pl in
                        Button {
                            selectedPlaylist = pl
                        } label: {
                            PlaylistCard(playlist: pl)
                        }
                        .buttonStyle(BounceButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }

            // 排行榜
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "汽水热歌榜", subtitle: "实时更新")
                VStack(spacing: 0) {
                    ForEach(Array(MockData.ranks.enumerated()), id: \.element.id) { idx, item in
                        RankRow(index: idx + 1, item: item) {
                            if let s = songs.first(where: { $0.title == item.title }) {
                                player.play(s, queue: songs)
                                player.isPlayerPresented = true
                            } else {
                                player.show(toast: "已加入播放队列")
                            }
                        }
                        if idx < MockData.ranks.count - 1 {
                            Divider().overlay(Soda.divider).padding(.leading, 46)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

            Spacer(minLength: 120)
        }
        .padding(.top, 4)
    }

    // MARK: 搜索结果

    private var resultBody: some View {
        VStack(spacing: 0) {
            if results.isEmpty && (onlineState == .searching || !onlineResults.isEmpty) {
                // 本地没结果、但在线有结果 / 正在搜 —— 空状态让位给下面的在线区
                EmptyView()
            } else if results.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "waveform.badge.magnifyingglass")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(Soda.ink(0.25))
                    Text("没有找到「\(query)」")
                        .font(.soda(14, .medium))
                        .foregroundStyle(Soda.ink(0.45))
                    Text("本地没有，试试下面的在线搜索")
                        .font(.soda(12))
                        .foregroundStyle(Soda.ink(0.3))
                }
                .padding(.top, 90)
            } else {
                ForEach(results) { song in
                    Button {
                        player.play(song, queue: results)
                        focused = false
                    } label: {
                        HStack(spacing: 12) {
                            CoverArt(song: song, size: 48, corner: 12, showSymbol: true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(song.title)
                                    .font(.soda(15, .semibold))
                                    .foregroundStyle(player.isCurrent(song) ? Soda.accent : .white)
                                    .lineLimit(1)
                                Text("\(song.artist) · \(song.album)")
                                    .font(.soda(12))
                                    .foregroundStyle(Soda.ink(0.42))
                                    .lineLimit(1)
                            }

                            Spacer()

                            if player.isCurrent(song) {
                                PlayingBars(active: player.isPlaying)
                            }
                            Image(systemName: "play.circle")
                                .font(.system(size: 22, weight: .light))
                                .foregroundStyle(Soda.ink(0.5))
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 9)
                    }
                    .buttonStyle(BounceButtonStyle())
                }
            }

            onlineSection
        }
        .padding(.top, 6)
    }

    // MARK: 在线结果

    @ViewBuilder
    private var onlineSection: some View {
        if mfEngine.plugins.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "puzzlepiece.extension")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Soda.textTertiary)
                Text("想搜全网？去「我的 → MusicFree 插件」导入一个源")
                    .font(.soda(11.5))
                    .foregroundStyle(Soda.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Text("在线 · \(onlinePluginNames)")
                        .font(.soda(12, .semibold))
                        .foregroundStyle(Soda.textTertiary)
                    if onlineState == .searching {
                        ProgressView().tint(Soda.accent).scaleEffect(0.55)
                    }
                    Spacer()
                    if onlineState == .done, !onlineResults.isEmpty {
                        Text("\(onlineResults.count) 首")
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.textTertiary.opacity(0.7))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 8)

                if onlineState == .failed, let onlineError {
                    Text(onlineError)
                        .font(.soda(11))
                        .foregroundStyle(Soda.textTertiary)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                }

                ForEach(onlineResults) { hit in
                    onlineRow(hit)
                }
            }
        }
    }

    private func onlineRow(_ hit: MusicFreeEngine.MFSearchHit) -> some View {
        let music = hit.music
        return Button {
            playOnline(hit)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: MFBridge.paletteColors(for: music.title),
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    if let raw = music.artwork, let url = URL(string: raw) {
                        AsyncImage(url: url) { phase in
                            if case .success(let image) = phase {
                                image.resizable().scaledToFill()
                            } else {
                                Color.clear
                            }
                        }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(music.title)
                        .font(.soda(15, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(music.artist.isEmpty ? "未知歌手" : music.artist)
                            .font(.soda(12))
                            .foregroundStyle(Soda.textTertiary)
                            .lineLimit(1)
                        Text(hit.pluginName)
                            .font(.soda(9, .bold))
                            .foregroundStyle(Soda.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Soda.accent.opacity(0.12)))
                    }
                }

                Spacer()

                if playingID == music.id {
                    ProgressView().tint(Soda.accent).scaleEffect(0.7)
                } else {
                    Text(music.duration > 0 ? TimeFmt.mmss(music.duration) : "")
                        .font(.soda(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Soda.textTertiary.opacity(0.7))
                    Image(systemName: "play.circle")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(Soda.textTertiary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                addToPlaylistMusic = music
                addToPlaylistPluginID = hit.pluginID
            } label: {
                Label("加入歌单", systemImage: "text.badge.plus")
            }
            Button {
                player.enqueue(MFBridge.register(music, pluginID: hit.pluginID))
            } label: {
                Label("加入播放队列", systemImage: "square.and.arrow.down")
            }
            Button {
                player.toggleLike(MFBridge.register(music, pluginID: hit.pluginID))
            } label: {
                Label(player.likedIDs.contains(MFBridge.songID(for: music)) ? "取消喜欢" : "喜欢",
                      systemImage: "heart")
            }
        }
    }

    // MARK: 在线搜索动作

    private func scheduleOnlineSearch(_ text: String) {
        searchTask?.cancel()
        let keyword = text.trimmingCharacters(in: .whitespaces)

        guard !keyword.isEmpty else {
            onlineResults = []
            onlineState = .idle
            onlineError = nil
            return
        }
        guard mfEngine.plugins.contains(where: { $0.enabled }) else {
            onlineResults = []
            onlineState = .idle
            return
        }
        onlineState = .searching

        searchTask = Task {
            // 打字停顿 450ms 再发请求，避免一个字一次网络
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }

            let outcome = await MusicFreeEngine.shared.searchAll(keyword: keyword)
            guard !Task.isCancelled else { return }
            onlineResults = outcome.hits
            onlineState = outcome.hits.isEmpty ? .failed : .done
            onlineError = outcome.hits.isEmpty
                ? (outcome.failures.first.map { "\($0.name)：\($0.message)" } ?? "没搜到")
                : nil
        }
    }

    /// 标题用：当前参与搜索的插件名（全部启用的一起搜）
    private var onlinePluginNames: String {
        let names = mfEngine.plugins.filter { $0.enabled }.map(\.name)
        if names.isEmpty { return "MusicFree" }
        return names.count <= 2 ? names.joined(separator: " / ") : "\(names.count) 个插件"
    }

    private func onlinePluginCandidate() -> MFPlugin? {
        if let current = onlinePlugin, mfEngine.plugins.contains(where: { $0.id == current.id }) {
            return current
        }
        return mfEngine.plugins.first(where: { $0.enabled })
    }

    private func playOnline(_ hit: MusicFreeEngine.MFSearchHit) {
        let music = hit.music
        playingID = music.id
        focused = false

        Task {
            do {
                let source = try await MusicFreeEngine.shared.mediaSource(pluginID: hit.pluginID, music: music)
                let song = MFBridge.register(music, pluginID: hit.pluginID)
                player.playExternal(song, url: source.url, headers: source.headers)
            } catch {
                if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                    MFAccountStore.shared.markExpired(hit.pluginID)
                    player.show(toast: "登录已过期，去「MusicFree 插件」重新登录")
                } else {
                    player.show(toast: error.localizedDescription)
                }
            }
            playingID = nil
        }
    }
}

// MARK: - 歌单卡片

struct PlaylistCard: View {
    let playlist: Playlist

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                LinearGradient(colors: playlist.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(Soda.ink(0.18))
                    .frame(width: 90)
                    .blur(radius: 26)
                    .offset(x: -30, y: -34)
                Image(systemName: playlist.symbol)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Soda.ink(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                HStack(spacing: 3) {
                    Image(systemName: "play.fill").font(.system(size: 8, weight: .bold))
                    Text(TimeFmt.count(playlist.playCount)).font(.soda(10, .semibold))
                }
                .foregroundStyle(Soda.textPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(.black.opacity(0.35)))
                .padding(8)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Soda.ink(0.1), lineWidth: 0.8)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.soda(13.5, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(1)
                Text(playlist.subtitle)
                    .font(.soda(11))
                    .foregroundStyle(Soda.ink(0.38))
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - 榜单行

struct RankRow: View {
    let index: Int
    let item: RankItem
    var onPlay: () -> Void

    private var trendView: some View {
        Group {
            if item.trend > 0 {
                Image(systemName: "arrow.up").foregroundStyle(Soda.accent)
            } else if item.trend < 0 {
                Image(systemName: "arrow.down").foregroundStyle(Soda.like)
            } else {
                Image(systemName: "minus").foregroundStyle(Soda.ink(0.25))
            }
        }
        .font(.system(size: 9, weight: .bold))
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(index)")
                .font(.soda(14, .bold))
                .monospacedDigit()
                .foregroundStyle(index <= 3 ? Soda.accent : Soda.ink(0.35))
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.soda(14.5, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(item.artist)
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.ink(0.4))
                    trendView
                }
            }

            Spacer()

            Text(TimeFmt.count(item.heat))
                .font(.soda(10.5, .medium))
                .foregroundStyle(Soda.ink(0.32))

            Button(action: onPlay) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(Soda.ink(0.85))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }
}

// MARK: - 流式布局（搜索标签换行）

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var rowHeight: CGFloat = 0
        var total: CGFloat = 0

        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                total += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: total + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            sv.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
