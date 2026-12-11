//
//  PlayerScreen.swift
//  全屏播放页：唱片 / 歌词双模式，向下拖拽收起
//

import SwiftUI

struct PlayerScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var downloads = DownloadManager.shared
    @ObservedObject private var linkCache = LinkCache.shared
    @ObservedObject private var lyricOffset = LyricOffsetStore.shared
    @ObservedObject private var effects = AudioEffectsManager.shared
    @ObservedObject private var route = AudioRouteMonitor.shared

    @State private var mode: PlayMode = .disc
    @State private var dragOffset: CGFloat = 0

    /// 拖拽进度（0…1），用来做缩放和压暗
    private var dragProgress: CGFloat { min(1, max(0, dragOffset / 260)) }

    /// 橡皮筋阻尼：240 以内跟手，超过后按 0.32 增长，拖到底也不会把页面撕开
    private func damped(_ raw: CGFloat) -> CGFloat {
        let knee: CGFloat = 240
        if raw <= knee { return raw }
        return knee + (raw - knee) * 0.32
    }
    @State private var sheetRoute: PlayerSheetRoute?
    @State private var showSleepOptions = false
    @State private var artistProfile: ArtistProfile?

    /// 同一个 view 上挂多个 .sheet 容易互相抢，统一走一个枚举路由
    enum PlayMode { case disc, lyric }
    enum PlayerSheetRoute: String, Identifiable {
        case comments, queue, link, lyricOffset, effects
        var id: String { rawValue }
    }

    private var song: Song? { player.currentSong }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let song {
                    AuroraBackground(colors: song.cover)
                        .opacity(0.95)
                    LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.55)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                } else {
                    Soda.stageDark
                }

                VStack(spacing: 0) {
                    topBar

                    if player.isDemoMode {
                        demoBanner
                    }

                    ZStack {
                        if let song {
                            switch mode {
                            case .disc:
                                discView(song: song, size: min(geo.size.width * 0.70, 320))
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                            mode = .lyric
                                        }
                                    }
                                    .transition(.scale.combined(with: .opacity))
                            case .lyric:
                                LyricsPanel(song: song,
                                            elapsed: player.elapsed,
                                            offset: lyricOffset.offset(for: song.id)) { time in
                                    // 点了某句 → 跳到"那句真正开始响"的位置
                                    let target = max(0, time - lyricOffset.offset(for: song.id))
                                    player.seek(toFraction: target / max(1, player.duration))
                                }
                                .transition(.opacity)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)

                    bottomBlock
                }
                .padding(.bottom, 6)
            }
            .offset(y: dragOffset)
            .scaleEffect(1 - dragProgress * 0.055, anchor: .top)
            .gesture(
                DragGesture()
                    .onChanged { v in
                        guard v.translation.height > 0 else { return }
                        dragOffset = damped(v.translation.height)
                    }
                    .onEnded { v in
                        let shouldDismiss = v.translation.height > 120
                            || v.predictedEndTranslation.height > 340

                        if shouldDismiss {
                            // 先滑出去再关，不要生硬地直接消失
                            withAnimation(.easeIn(duration: 0.2)) { dragOffset = 900 }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                player.isPlayerPresented = false
                                dragOffset = 0
                            }
                        } else {
                            withAnimation(.interpolatingSpring(stiffness: 240, damping: 26)) {
                                dragOffset = 0
                            }
                        }
                    }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: player.lyricFocusToken) { _, _ in
            withAnimation(.easeInOut(duration: 0.25)) { mode = .lyric }
        }
        .confirmationDialog("定时关闭", isPresented: $showSleepOptions, titleVisibility: .visible) {
            Button("15 分钟") { player.setSleepTimer(minutes: 15) }
            Button("30 分钟") { player.setSleepTimer(minutes: 30) }
            Button("60 分钟") { player.setSleepTimer(minutes: 60) }
            Button("播完这首") { player.sleepUntilEndOfTrack() }
            if player.sleepEnd != nil || player.stopAfterCurrent {
                Button("关闭定时", role: .destructive) {
                    player.cancelSleepTimer()
                    player.show(toast: "定时已取消")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(player.sleepEnd == nil && !player.stopAfterCurrent
                 ? "到点自动暂停播放"
                 : "当前：\(player.sleepText)")
        }
        .sheet(item: $sheetRoute) { route in
            switch route {
            case .comments:
                if let song {
                    CommentsSheet(song: song)
                        .presentationDetents([.fraction(0.72), .large])
                        .presentationDragIndicator(.hidden)
                        .presentationCornerRadius(Soda.Radius.sheet)
                        .presentationBackground(Soda.bgElevated)
                }
            case .queue:
                QueueSheet()
                    .presentationDetents([.fraction(0.78), .large])
                    .presentationDragIndicator(.hidden)
                    .presentationCornerRadius(Soda.Radius.sheet)
                    .presentationBackground(Soda.bgElevated)
            case .effects:
                EffectsSheet()
                    .environmentObject(player)
                    .presentationDetents([.fraction(0.62), .large])
                    .presentationDragIndicator(.hidden)
                    .presentationCornerRadius(Soda.Radius.sheet)
                    .presentationBackground(Soda.bgElevated)
            case .lyricOffset:
                if let song {
                    LyricOffsetSheet(song: song)
                        .presentationDetents([.fraction(0.56)])
                        .presentationDragIndicator(.hidden)
                        .presentationCornerRadius(Soda.Radius.sheet)
                        .presentationBackground(Soda.bgElevated)
                }
            case .link:
                if let song {
                    LinkInfoSheet(song: song)
                        .presentationDetents([.fraction(0.46), .large])
                        .presentationDragIndicator(.hidden)
                        .presentationCornerRadius(Soda.Radius.sheet)
                        .presentationBackground(Soda.bgElevated)
                }
            }
        }
        .fullScreenCover(item: $artistProfile) { profile in
            ArtistScreen(profile: profile)
        }
    }

    // MARK: 顶栏

    /// 演示模式下的一条提示：内置 6 首没有音频文件，别让人以为是坏了
    private var demoBanner: some View {
        Button {
            player.goImportAudio()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 10, weight: .bold))
                Text("演示模式 · 当前歌曲没有音频文件")
                    .font(.soda(10.5, .semibold))
                Text("去导入")
                    .font(.soda(10.5, .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(.white.opacity(0.22)))
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(.black.opacity(0.28)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
    }

    private var topBar: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(.white.opacity(0.25))
                .frame(width: 38, height: 4.5)
                .padding(.top, 10)

            HStack {
                GlassCircleButton(icon: "chevron.down", size: 36, tint: .white) {
                    player.isPlayerPresented = false
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(mode == .disc ? "正在播放" : "歌词")
                        .font(.soda(12, .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                    HStack(spacing: 4) {
                        if route.isExternal, let label = route.routeLabel {
                            Image(systemName: route.symbolName)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Soda.accent)
                            Text(label)
                                .font(.soda(9.5, .semibold))
                                .foregroundStyle(Soda.accent)
                            Text("·")
                                .font(.soda(9.5))
                                .foregroundStyle(.white.opacity(0.3))
                        }
                        Text("来自「\(song?.album ?? "汽水音乐")」")
                            .font(.soda(10.5, .medium))
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                }
                Spacer()
                GlassCircleButton(icon: "ellipsis", size: 36, tint: .white) {
                    player.show(toast: "更多操作")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 2)
        }
    }

    // MARK: 唱片

    private func discView(song: Song, size: CGFloat) -> some View {
        ZStack {
            // 外圈光晕
            Circle()
                .fill(
                    RadialGradient(colors: [song.cover[0].opacity(0.55), .clear],
                                   center: .center, startRadius: size * 0.2, endRadius: size * 0.78)
                )
                .frame(width: size * 1.5, height: size * 1.5)
                .blur(radius: 30)

            // 黑胶盘体
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0x1C1C1E), .black],
                                     center: .center, startRadius: size * 0.05, endRadius: size * 0.55))
                .frame(width: size, height: size)
                .overlay {
                    ForEach(0..<6, id: \.self) { i in
                        Circle()
                            .strokeBorder(.white.opacity(0.05), lineWidth: 1)
                            .padding(CGFloat(i) * size * 0.038 + size * 0.05)
                    }
                }
                .overlay {
                    // 高光
                    Circle()
                        .fill(
                            AngularGradient(colors: [.clear, .white.opacity(0.16), .clear, .clear],
                                            center: .center)
                        )
                        .blur(radius: 6)
                        .padding(size * 0.02)
                }
                .shadow(color: .black.opacity(0.6), radius: 24, y: 14)

            // 中心封面
            CoverArt(song: song, size: size * 0.52, corner: size * 0.26)
                .shadow(color: .black.opacity(0.5), radius: 10)

            // 中心孔
            Circle()
                .fill(Color(hex: 0x0A0A0A))
                .frame(width: size * 0.055, height: size * 0.055)
                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
        }
        .frame(width: size, height: size)
        .spinning(player.isPlaying)
    }

    // MARK: 底部控制区

    private var bottomBlock: some View {
        VStack(spacing: 0) {
            if let song {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(song.title)
                            .font(.soda(23, .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(song.artist)
                                .font(.soda(13, .semibold))
                                .foregroundStyle(.white.opacity(0.72))
                                .underline(true, color: .white.opacity(0.18))
                                .onTapGesture {
                                    artistProfile = MockData.artist(named: song.artist)
                                }
                            ForEach(song.tags.prefix(1), id: \.self) { t in
                                TagPill(text: t)
                            }

                            if linkCache.link(for: song.id) != nil {
                                Button {
                                    sheetRoute = .link
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "link")
                                            .font(.system(size: 8, weight: .bold))
                                        Text(linkCache.savedText(for: song.id))
                                            .font(.soda(9.5, .semibold))
                                    }
                                    .foregroundStyle(Soda.accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(Soda.accent.opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Spacer()

                    Button { player.toggleLike(song) } label: {
                        Image(systemName: player.likedIDs.contains(song.id) ? "heart.fill" : "heart")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(player.likedIDs.contains(song.id) ? Soda.like : .white.opacity(0.9))
                            .symbolEffect(.bounce, value: player.likedIDs.contains(song.id))
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(BounceButtonStyle())

                    Button { player.toggleCollect(song) } label: {
                        Image(systemName: player.collectedIDs.contains(song.id) ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(player.collectedIDs.contains(song.id) ? Soda.star : .white.opacity(0.9))
                            .symbolEffect(.bounce, value: player.collectedIDs.contains(song.id))
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(BounceButtonStyle())
                }
                .padding(.horizontal, 26)
                .padding(.top, 4)

                // 进度条
                VStack(spacing: 0) {
                    SodaProgressBar(progress: player.progress, height: 3.5) { f in
                        player.seek(toFraction: f)
                    }
                    HStack {
                        Text(player.elapsedText)
                            .font(.soda(10.5, .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Text(player.durationText)
                            .font(.soda(10.5, .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, 26)
                .padding(.top, 10)

                // 主控制
                HStack(spacing: 0) {
                    Button { player.repeatMode = player.repeatMode.next } label: {
                        Image(systemName: player.repeatMode.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(player.repeatMode == .list ? .white.opacity(0.55) : Soda.accent)
                            .frame(width: 46, height: 46)
                    }
                    .buttonStyle(BounceButtonStyle())

                    Spacer()

                    Button { player.previous() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 46)
                    }
                    .buttonStyle(BounceButtonStyle())

                    Button { player.toggle(song) } label: {
                        ZStack {
                            Circle()
                                .fill(Soda.accent)
                                .frame(width: 66, height: 66)
                                .shadow(color: Soda.accent.opacity(0.5), radius: 22, y: 6)
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 25, weight: .heavy))
                                .foregroundStyle(.black)
                                .offset(x: player.isPlaying ? 0 : 2)
                        }
                    }
                    .buttonStyle(BounceButtonStyle())
                    .padding(.horizontal, 16)

                    Button { player.next() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 46)
                    }
                    .buttonStyle(BounceButtonStyle())

                    Spacer()

                    Button { withAnimation(.easeInOut(duration: 0.25)) { mode = mode == .disc ? .lyric : .disc } } label: {
                        Image(systemName: mode == .disc ? "text.quote" : "opticaldisc")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 46, height: 46)
                    }
                    .buttonStyle(BounceButtonStyle())
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)

                // 次操作
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        utilityPill(icon: "list.bullet", text: "队列 \(player.queue.count)") {
                            sheetRoute = .queue
                        }
                        utilityPill(icon: "ellipsis.bubble", text: TimeFmt.count(song.commentBase)) {
                            sheetRoute = .comments
                        }
                        utilityPill(icon: downloads.isDownloaded(song.id) ? "checkmark.circle" : "arrow.down.circle",
                                    text: downloadLabel(song)) {
                            handleDownload(song)
                        }
                        utilityPill(icon: "waveform", text: "Hi-Res") {
                            player.show(toast: "当前音质：Hi-Res 无损")
                        }
                        utilityPill(icon: "textformat.size",
                                    text: lyricOffset.text(for: song.id),
                                    highlighted: lyricOffset.hasOffset(song.id)) {
                            sheetRoute = .lyricOffset
                        }
                        utilityPill(icon: "slider.horizontal.3",
                                    text: effects.enabled ? effects.preset.name : "音效",
                                    highlighted: effects.enabled) {
                            sheetRoute = .effects
                        }
                        utilityPill(icon: "gauge",
                                    text: player.rateText,
                                    highlighted: player.playbackRate != 1.0) {
                            player.cyclePlaybackRate()
                        }
                        utilityPill(icon: "timer",
                                    text: player.sleepText,
                                    highlighted: player.sleepEnd != nil || player.stopAfterCurrent) {
                            showSleepOptions = true
                        }
                    }
                    .padding(.horizontal, 22)
                }
                .padding(.top, 14)
                .padding(.bottom, 10)
            }
        }
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        )
    }

    // MARK: 下载

    private func downloadLabel(_ song: Song) -> String {
        if downloads.isDownloaded(song.id) { return "已下载" }
        if let item = downloads.item(for: song.id) {
            switch item.state {
            case .queued:  return "排队中"
            case .running: return "下载中 \(Int(item.progress * 100))%"
            case .paused:  return "继续下载"
            default:       break
            }
        }
        return "下载"
    }

    private func handleDownload(_ song: Song) {
        switch downloads.start(song) {
        case .started:
            player.show(toast: "开始下载《\(song.title)》")
        case .queued:
            player.show(toast: "已加入下载队列")
        case .resumed:
            player.show(toast: "继续下载《\(song.title)》")
        case .alreadyDownloaded:
            player.show(toast: "已经在本地了")
        case .downloading:
            player.show(toast: "正在下载中…")
        case .noSource:
            player.show(toast: "这首没有音源，填 Song.audioURL 后可下载")
        case .needsWiFi:
            player.show(toast: "已开启「仅 Wi-Fi 下载」，连上 Wi-Fi 再下")
        }
    }

    private func utilityPill(icon: String,
                             text: String,
                             highlighted: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(text).font(.soda(12, .medium))
            }
            .foregroundStyle(highlighted ? Soda.accent : .white.opacity(0.78))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(highlighted ? Soda.accent.opacity(0.16) : .white.opacity(0.09)))
            .overlay(Capsule().strokeBorder(highlighted ? Soda.accent.opacity(0.34) : .white.opacity(0.07),
                                            lineWidth: 0.6))
        }
        .buttonStyle(BounceButtonStyle())
    }
}

// MARK: - 歌词面板

struct LyricsPanel: View {
    let song: Song
    let elapsed: TimeInterval
    /// 校准偏移：正数 = 歌词提前
    var offset: Double = 0

    @ObservedObject private var alignStore = LyricAlignStore.shared

    /// 有逐行对齐就用对齐后的时间，否则用原始 LRC
    private var lines: [LyricLine] {
        guard let times = alignStore.times(for: song.id, lineCount: song.lyrics.count) else {
            return song.lyrics
        }
        return zip(song.lyrics, times).map { line, newTime in
            let delta = newTime - line.time
            return LyricLine(time: newTime,
                             text: line.text,
                             words: line.words.map { LyricWord(text: $0.text, time: $0.time + delta) })
        }
    }
    /// 点某一句 → 跳到那句
    var onSeek: (TimeInterval) -> Void = { _ in }

    private var adjustedElapsed: TimeInterval {
        max(0, elapsed + offset)
    }

    private var currentIndex: Int {
        let idx = lines.lastIndex(where: { $0.time <= adjustedElapsed + 0.05 }) ?? 0
        return max(0, idx)
    }

    /// 翻译行按时间就近匹配（两条 LRC 的时间戳不会完全相等）
    private func translation(for line: LyricLine) -> String? {
        guard !song.translatedLyrics.isEmpty else { return nil }
        let matched = song.translatedLyrics.min { a, b in
            abs(a.time - line.time) < abs(b.time - line.time)
        }
        guard let matched, abs(matched.time - line.time) <= 0.4 else { return nil }
        let text = matched.text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    var body: some View {
        ScrollViewReader { sp in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                        KaraokeLine(
                            line: line,
                            isCurrent: index == currentIndex,
                            isPast: index < currentIndex,
                            elapsed: adjustedElapsed,
                            translation: translation(for: line)
                        )
                        .id(index)
                        .animation(.easeOut(duration: 0.28), value: currentIndex)
                        .onTapGesture { onSeek(line.time) }
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 180)
            }
            .mask(
                LinearGradient(colors: [.clear, .black, .black, .black, .clear],
                               startPoint: .top, endPoint: .bottom)
            )
            .onChange(of: currentIndex) { _, newValue in
                withAnimation(.easeInOut(duration: 0.4)) {
                    sp.scrollTo(newValue, anchor: .center)
                }
            }
            .onAppear {
                sp.scrollTo(currentIndex, anchor: .center)
            }
        }
    }
}

// MARK: - 卡拉OK逐字高亮

/// 当前行按「字」渲染：每个 token 用自己时间戳算进度，唱到哪亮到哪。
/// 其他行直接一段 Text（省得几百个小视图每帧重排）。
struct KaraokeLine: View {
    let line: LyricLine
    let isCurrent: Bool
    let isPast: Bool
    let elapsed: TimeInterval
    var translation: String? = nil

    private var font: Font {
        .soda(isCurrent ? 21 : 17.5, isCurrent ? .bold : .medium)
    }

    private var baseColor: Color {
        .white.opacity(isPast ? 0.18 : 0.42)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Group {
                if isCurrent, !line.words.isEmpty {
                    FlowLayout(spacing: 0, lineSpacing: 7) {
                        ForEach(Array(line.words.enumerated()), id: \.element.id) { index, word in
                            token(word, index: index)
                        }
                    }
                } else {
                    Text(line.text)
                        .font(font)
                        .foregroundStyle(isPast ? Soda.accent : baseColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let translation, !translation.isEmpty {
                Text(translation)
                    .font(.soda(isCurrent ? 12 : 11, .medium))
                    .foregroundStyle(.white.opacity(isCurrent ? 0.66 : (isPast ? 0.22 : 0.34)))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(isCurrent ? 1 : 0.985, anchor: .leading)
    }

    private func token(_ word: LyricWord, index: Int) -> some View {
        let span = max(0.08, nextTime(after: index) - word.time)
        let progress = min(1, max(0, (elapsed - word.time) / span))

        return ZStack(alignment: .leading) {
            Text(word.text)
                .font(font)
                .foregroundStyle(.white.opacity(0.30))

            Text(word.text)
                .font(font)
                .foregroundStyle(Soda.accent)
                .shadow(color: Soda.accent.opacity(0.55), radius: 10)
                .mask(alignment: .leading) {
                    GeometryReader { g in
                        Rectangle()
                            .frame(width: max(0, g.size.width * progress))
                    }
                }
        }
    }

    private func nextTime(after index: Int) -> TimeInterval {
        if index + 1 < line.words.count { return line.words[index + 1].time }
        return line.time + 6
    }
}
