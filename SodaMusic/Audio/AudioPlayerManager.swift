//
//  AudioPlayerManager.swift
//  播放内核：AVPlayer（有 URL 时）+ 演示时钟（无音频素材时）
//  这样工程拉下来就能直接跑满交互，不需要塞 mp3。
//

import Foundation
import AVFoundation
import Combine
import SwiftUI   // withAnimation（Toast 用）

enum RepeatMode: String, CaseIterable {
    case list, single, shuffle

    var icon: String {
        switch self {
        case .list:    return "repeat"
        case .single:  return "repeat.1"
        case .shuffle: return "shuffle"
        }
    }

    var next: RepeatMode {
        switch self {
        case .list:    return .single
        case .single:  return .shuffle
        case .shuffle: return .list
        }
    }

    var name: String {
        switch self {
        case .list:    return "列表循环"
        case .single:  return "单曲循环"
        case .shuffle: return "随机播放"
        }
    }
}

extension Notification.Name {
    /// 播放页里的「去导入音源」按钮用它切到「我的」tab
    static let sodaOpenProfile = Notification.Name("soda.openProfile")
}

@MainActor
final class AudioPlayerManager: ObservableObject {

    // MARK: 对外状态
    @Published private(set) var currentSong: Song?
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 1

    @Published var isPlayerPresented = false
    @Published var repeatMode: RepeatMode = .list {
        didSet { persist() }
    }
    /// 外观：深色 / 浅色 / 跟随系统
    @Published var appearance: AppearanceMode = .dark {
        didSet { persist() }
    }
    @Published var likedIDs: Set<String> = []
    @Published var collectedIDs: Set<String> = []
    @Published var collectedPlaylistIDs: Set<String> = []
    @Published private(set) var recentSongIDs: [String] = []
    /// songID -> 上次播放时间（播放历史按天分组用）
    @Published private(set) var recentAt: [String: TimeInterval] = [:]
    @Published var toast: String?

    /// 外部设备接入时用来踢一下歌词模式（UUID 每次不同，onChange 才认得出）
    @Published private(set) var lyricFocusToken = UUID()

    /// 正在走演示时钟：界面照常动，但没有真实音频
    @Published private(set) var isDemoMode = false

    /// 倍速
    @Published private(set) var playbackRate: Double = 1.0
    /// 定时关闭
    @Published private(set) var sleepEnd: Date?
    @Published private(set) var sleepRemaining: TimeInterval = 0
    @Published private(set) var stopAfterCurrent = false

    /// 当前播放队列：从歌单进来的就是整个歌单，单曲进来就一首
    @Published private(set) var queue: [Song] = []

    // MARK: 内部
    private var avPlayer: AVPlayer?
    private var timeObserver: Any?
    private var sleepTicker: Timer?

    // MARK: AutoMix（交叉淡入）
    /// 0 = 关闭，其余是淡入淡出秒数
    @Published private(set) var autoMixSeconds: Double = 0
    private var isCrossfading = false
    private var incomingPlayer: AVPlayer?
    private var incomingItem: AVPlayerItem?
    private var incomingSong: Song?
    private var crossfadeTimer: Timer?
    private var prefetched: [String: (url: URL, headers: [String: String])] = [:]
    private var prefetchTask: Task<Void, Never>?
    private var statusObservation: NSKeyValueObservation?
    /// 当前这条 item 是不是"回退后重解析"来的
    private var currentItemIsFallback = false
    /// 每首歌每次加载只回退一次，防止源一直给坏链导致死循环
    private var attemptedFallbackForSong: String?
    private var ticker: Timer?
    /// 0.1s 一跳：进度条和逐字歌词才够顺
    private let tickInterval: TimeInterval = 0.1

    private var toastTask: Task<Void, Never>?
    private var suppressPersist = false

    init() {
        configureSession()
        restoreLibrary()

        // 音效参数一改，就让当前这首歌重新挂载 tap
        AudioEffectsManager.shared.onNeedsReload = { [weak self] in
            self?.reloadForEffects()
        }

        restoreAutoMix()

        PlaybackSettings.shared.onMixModeChanged = { [weak self] in
            self?.applyAudioSessionMode()
        }
    }

    // MARK: - 计算属性

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    var elapsedText: String { TimeFmt.mmss(elapsed) }
    var durationText: String { TimeFmt.mmss(duration) }

    func progress(for song: Song) -> Double {
        guard currentSong?.id == song.id else { return 0 }
        return progress
    }

    func isCurrent(_ song: Song) -> Bool { currentSong?.id == song.id }

    // MARK: - 会话

    private func configureSession() {
        #if os(iOS)
        applyAudioSessionMode()
        #endif
    }

    /// 按「混音模式」重新配置 AVAudioSession
    func applyAudioSessionMode() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        let mode = PlaybackSettings.shared.mixMode

        try? session.setCategory(.playback, mode: .default, options: mode.sessionOptions)

        if isPlaying {
            // 先释放再重新拿：mode 从 duck 切回独占时，别人的音量才会恢复
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            try? session.setActive(true)
        } else {
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
        }
        #endif
    }

    // MARK: - 播放入口

    /// 播放某首；传 queue 可同步整条队列（feed 里滚动就用它）
    func play(_ song: Song, queue newQueue: [Song]? = nil) {
        if let q = newQueue, !q.isEmpty { queue = q }
        else if queue.isEmpty { queue = [song] }

        if currentSong?.id == song.id {
            if !isPlaying { resume() }
            return
        }

        currentSong = song
        duration = max(1, song.duration)
        elapsed = 0
        rememberPlayed(song)
        load(song)
        resume()
    }

    func play(byID id: String) {
        if let s = (queue + MockData.songs).first(where: { $0.id == id }) {
            play(s)
        }
    }

    func toggle(_ song: Song? = nil) {
        if let s = song, currentSong?.id != s.id {
            play(s)
            return
        }
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard currentSong != nil else { return }
        isPlaying = true
        avPlayer?.play()
        if playbackRate != 1.0 { avPlayer?.rate = Float(playbackRate) }
        startTicker()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    func pause() {
        isPlaying = false
        avPlayer?.pause()
    }

    func next() {
        guard let cur = currentSong else { return }
        let list = queue.isEmpty ? MockData.songs : queue
        if repeatMode == .single {
            seek(toFraction: 0)
            return
        }
        let pool = repeatMode == .shuffle ? Array(list.shuffled().prefix(1)) : list
        guard let idx = pool.firstIndex(where: { $0.id == cur.id }) else {
            if let first = pool.first { play(first) }
            return
        }
        let nxt = pool[(idx + 1) % pool.count]
        play(nxt)
    }

    func previous() {
        guard let cur = currentSong else { return }
        // 播放超过 3 秒时，上一首 = 回到开头（和各大播放器一致）
        if elapsed > 3 {
            seek(toFraction: 0)
            return
        }
        let list = queue.isEmpty ? MockData.songs : queue
        guard let idx = list.firstIndex(where: { $0.id == cur.id }) else { return }
        play(list[(idx - 1 + list.count) % list.count])
    }

    func seek(toFraction f: Double) {
        let clamped = min(1, max(0, f))
        elapsed = clamped * duration
        if let p = avPlayer {
            let t = CMTime(seconds: elapsed, preferredTimescale: 600)
            p.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    // MARK: - AutoMix

    var autoMixText: String {
        autoMixSeconds <= 0 ? "关闭" : "\(Int(autoMixSeconds)) 秒"
    }

    func setAutoMix(seconds: Double) {
        autoMixSeconds = max(0, seconds)
        UserDefaults.standard.set(autoMixSeconds, forKey: "soda.autoMixSeconds")

        if autoMixSeconds == 0 {
            cancelCrossfade()
            avPlayer?.volume = 1
            prefetched.removeAll()
        } else {
            prefetchNextForAutoMix()
        }
        show(toast: autoMixSeconds == 0 ? "AutoMix 已关闭" : "AutoMix：淡入淡出 \(Int(autoMixSeconds)) 秒")
    }

    private func restoreAutoMix() {
        autoMixSeconds = UserDefaults.standard.double(forKey: "soda.autoMixSeconds")
    }

    /// 下一首（shuffle 不参与，随机没法提前预取）
    private func nextSongCandidate() -> Song? {
        guard let cur = currentSong, repeatMode != .single, repeatMode != .shuffle else { return nil }
        let list = queue.isEmpty ? MockData.songs : queue
        guard let index = list.firstIndex(where: { $0.id == cur.id }) else { return list.first }
        let next = list[(index + 1) % list.count]
        return next.id == cur.id ? nil : next
    }

    /// 提前把下一首的地址解析好，淡入时才不会卡
    private func prefetchNextForAutoMix() {
        prefetchTask?.cancel()
        guard autoMixSeconds > 0, let next = nextSongCandidate() else { return }

        prefetchTask = Task { [weak self] in
            guard let self else { return }
            let media = await self.resolveForPrefetch(next)
            guard let media else { return }
            self.prefetched[next.id] = media
        }
    }

    private func resolveForPrefetch(_ song: Song) async -> (url: URL, headers: [String: String])? {
        if let local = DownloadManager.shared.localURL(for: song.id) { return (local, [:]) }
        if let cached = LinkCache.shared.url(for: song.id) { return (cached, [:]) }
        if let url = song.audioURL { return (url, [:]) }

        if song.id.hasPrefix("mf-"),
           let record = ExternalLibrary.shared.record(id: song.id),
           let pluginID = record.mfPluginID,
           let raw = record.mfRawJSON {
            let music = MFMusic(id: song.id,
                                title: song.title,
                                artist: song.artist,
                                album: song.album,
                                artwork: song.coverURL?.absoluteString,
                                duration: song.duration,
                                platform: record.platform,
                                rawJSON: raw)
            if let source = try? await MusicFreeEngine.shared.mediaSource(
                pluginID: pluginID,
                music: music,
                quality: PlaybackSettings.shared.quality.musicFreeCode) {
                return (source.url, source.headers)
            }
        }

        if song.jsSourceID != nil || JSSourceEngine.shared.activeSource != nil,
           let resolved = try? await JSSourceEngine.shared.resolveMusicURLWithFallback(song: song) {
            return (resolved.url, [:])
        }
        return nil
    }

    private func beginCrossfade() {
        guard let next = nextSongCandidate(), let media = prefetched[next.id] else { return }

        isCrossfading = true
        incomingSong = next

        let asset = media.headers.isEmpty
            ? AVURLAsset(url: media.url)
            : AVURLAsset(url: media.url, options: ["AVURLAssetHTTPHeaderFieldsKey": media.headers])
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        player.volume = 0
        incomingPlayer = player
        incomingItem = item
        player.play()

        let steps = 24
        let interval = max(0.05, autoMixSeconds / Double(steps))
        var step = 0
        crossfadeTimer?.invalidate()
        crossfadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self else { timer.invalidate(); return }
                step += 1
                let progress = Float(min(1, Double(step) / Double(steps)))
                self.avPlayer?.volume = 1 - progress
                self.incomingPlayer?.volume = progress

                if step >= steps {
                    timer.invalidate()
                    self.crossfadeTimer = nil
                    self.completeCrossfade()
                }
            }
        }
    }

    private func completeCrossfade() {
        guard let player = incomingPlayer, let item = incomingItem, let song = incomingSong else {
            cancelCrossfade()
            return
        }

        let position = CMTimeGetSeconds(player.currentTime())

        // 先把 crossfade 状态摘干净，再 teardown，否则 teardown 会把刚淡进来的播 pause 掉
        crossfadeTimer?.invalidate()
        crossfadeTimer = nil
        incomingPlayer = nil
        incomingItem = nil
        incomingSong = nil
        isCrossfading = false

        teardownAudio()          // 干掉旧播放器
        player.volume = 1
        attach(player: player, item: item)

        currentSong = song
        elapsed = position.isFinite ? max(0, position) : 0
        duration = max(1, song.duration)
        rememberPlayed(song)
        prefetched.removeValue(forKey: song.id)

        prefetchNextForAutoMix()
    }

    private func cancelCrossfade() {
        crossfadeTimer?.invalidate()
        crossfadeTimer = nil
        incomingPlayer?.pause()
        incomingPlayer = nil
        incomingItem = nil
        incomingSong = nil
        isCrossfading = false
    }

    /// 演示模式下点提示条：收起播放页并切到「我的」
    func goImportAudio() {
        isPlayerPresented = false
        NotificationCenter.default.post(name: .sodaOpenProfile, object: nil)
    }

    /// 外部设备接上了：亮歌词（是否真做由设置决定）
    func handleExternalAudioConnected(_ label: String) {
        AudioRouteMonitor.shared.start()
        guard PlaybackSettings.shared.autoLyricOnExternal else { return }
        guard currentSong != nil else { return }

        isPlayerPresented = true
        lyricFocusToken = UUID()
        show(toast: "\(label) 已连接 · 自动切到歌词")
    }

    // MARK: 音效

    /// 音效参数变了：当前这首歌要重建 item 才会生效
    func reloadForEffects() {
        guard let song = currentSong else { return }
        let time = elapsed
        let wasPlaying = isPlaying

        load(song)

        let target = min(max(0, time), max(0.1, duration - 0.2))
        if target > 0.3 {
            elapsed = target
            avPlayer?.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        }
        if wasPlaying { resume() }
    }

    // MARK: 倍速

    var rateText: String {
        switch playbackRate {
        case 1.0:  return "倍速"
        case 0.75: return "0.75x"
        case 1.25: return "1.25x"
        case 1.5:  return "1.5x"
        case 2.0:  return "2.0x"
        default:   return String(format: "%.2gx", playbackRate)
        }
    }

    func cyclePlaybackRate() {
        let rates: [Double] = [1.0, 1.25, 1.5, 2.0, 0.75]
        let index = rates.firstIndex { abs($0 - playbackRate) < 0.001 } ?? 0
        playbackRate = rates[(index + 1) % rates.count]
        if isPlaying { avPlayer?.rate = Float(playbackRate) }
        show(toast: playbackRate == 1.0 ? "恢复正常速度" : "\(rateText) 播放")
    }

    // MARK: 定时关闭

    var sleepText: String {
        if stopAfterCurrent { return "播完停" }
        guard sleepEnd != nil else { return "定时" }
        let total = Int(max(0, sleepRemaining).rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    func setSleepTimer(minutes: Int) {
        cancelSleepTimer()
        sleepRemaining = Double(minutes) * 60
        sleepEnd = Date().addingTimeInterval(sleepRemaining)
        sleepTicker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickSleep() }
        }
        show(toast: "\(minutes) 分钟后自动停止")
    }

    func sleepUntilEndOfTrack() {
        cancelSleepTimer()
        stopAfterCurrent = true
        show(toast: "这首播完自动停止")
    }

    func cancelSleepTimer() {
        sleepTicker?.invalidate()
        sleepTicker = nil
        sleepEnd = nil
        sleepRemaining = 0
        stopAfterCurrent = false
    }

    private func tickSleep() {
        guard let end = sleepEnd else { return }
        sleepRemaining = max(0, end.timeIntervalSinceNow)
        guard sleepRemaining <= 0 else { return }
        cancelSleepTimer()
        pause()
        show(toast: "定时结束，已暂停")
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        show(toast: repeatMode.name)
    }

    func cycleAppearance() {
        appearance = appearance.next
        show(toast: "外观：\(appearance.title)")
    }

    // MARK: - 收藏 / 点赞（会落盘）

    func toggleLike(_ song: Song) {
        if likedIDs.contains(song.id) {
            likedIDs.remove(song.id)
        } else {
            likedIDs.insert(song.id)
            show(toast: "已喜欢 · 自动保存")
        }
        persist()
    }

    func toggleCollect(_ song: Song) {
        if collectedIDs.contains(song.id) {
            collectedIDs.remove(song.id)
            show(toast: "已取消收藏")
        } else {
            collectedIDs.insert(song.id)
            show(toast: "已加入我喜欢的音乐")
        }
        persist()
    }

    func toggleCollectPlaylist(_ playlist: Playlist) {
        if collectedPlaylistIDs.contains(playlist.id) {
            collectedPlaylistIDs.remove(playlist.id)
            show(toast: "已取消收藏歌单")
        } else {
            collectedPlaylistIDs.insert(playlist.id)
            show(toast: "已收藏歌单")
        }
        persist()
    }

    func likeCount(for song: Song) -> Int {
        song.likeBase + (likedIDs.contains(song.id) ? 1 : 0)
    }

    func share(_ song: Song) {
        show(toast: "分享链接已复制")
    }

    // MARK: - 本地库

    /// 当前 App 认识的所有歌：内置 6 首 + 外部来源导入的
    var allSongs: [Song] {
        var result = MockData.songs
        result += LocalMusicLibrary.shared.songs
        result += ExternalLibrary.shared.songs
        return result
    }

    /// 我喜欢的歌（内置在前，外部在后）
    var likedSongs: [Song] {
        allSongs.filter { likedIDs.contains($0.id) }
    }

    /// 最近播放（新的在前）
    var recentSongs: [Song] {
        let all = allSongs
        return recentSongIDs.compactMap { id in all.first(where: { $0.id == id }) }
    }

    /// 播放历史分组：今天 / 昨天 / 更早
    func recentSongs(in group: HistoryGroup) -> [Song] {
        let calendar = Calendar.current
        let now = Date()
        return recentSongs.filter { song in
            guard let stamp = recentAt[song.id] else { return group == .earlier }
            let date = Date(timeIntervalSince1970: stamp)
            switch group {
            case .today:    return calendar.isDateInToday(date)
            case .yesterday: return calendar.isDateInYesterday(date)
            case .earlier:  return !calendar.isDateInToday(date) && !calendar.isDateInYesterday(date)
            }
        }
    }

    func lastPlayedText(for song: Song) -> String {
        guard let stamp = recentAt[song.id] else { return "" }
        let date = Date(timeIntervalSince1970: stamp)
        let seconds = max(0, Date().timeIntervalSince(date))
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if Calendar.current.isDateInToday(date) { return "今天 \(timeString(date))" }
        if Calendar.current.isDateInYesterday(date) { return "昨天 \(timeString(date))" }
        let formatter = DateFormatter()
        formatter.dateFormat = "M 月 d 日"
        return formatter.string(from: date)
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    func clearHistory() {
        recentSongIDs = []
        recentAt = [:]
        persist()
        show(toast: "播放历史已清空")
    }

    var collectedPlaylists: [Playlist] {
        MockData.playlists.filter { collectedPlaylistIDs.contains($0.id) }
    }

    func resetLibrary() {
        likedIDs = []
        collectedIDs = []
        collectedPlaylistIDs = []
        recentSongIDs = []
        repeatMode = .list
        LibraryStorage.clear()
        persist()
        show(toast: "本地收藏已清空")
    }

    private func restoreLibrary() {
        let snap = LibraryStorage.load()
        suppressPersist = true
        likedIDs = Set(snap.liked)
        collectedIDs = Set(snap.collected)
        collectedPlaylistIDs = Set(snap.collectedPlaylists)
        recentSongIDs = snap.recent
        recentAt = snap.recentAt
        repeatMode = RepeatMode(rawValue: snap.repeatMode) ?? .list
        appearance = AppearanceMode(rawValue: snap.appearance) ?? .dark
        suppressPersist = false

        restoreQueue(snap)
    }

    /// 重建上次的队列（只恢复能查到的歌；外部的靠 ExternalLibrary 反查）
    private func restoreQueue(_ snap: LibrarySnapshot) {
        guard !snap.queueIDs.isEmpty else { return }
        let all = allSongs
        let restored = snap.queueIDs.compactMap { id in all.first(where: { $0.id == id }) }
        guard !restored.isEmpty else { return }

        queue = restored
        if let currentID = snap.queueCurrentID,
           let current = restored.first(where: { $0.id == currentID }) {
            currentSong = current
            duration = max(1, current.duration)
        }
    }

    private func persist() {
        guard !suppressPersist else { return }
        LibraryStorage.save(
            LibrarySnapshot(
                liked: Array(likedIDs),
                collected: Array(collectedIDs),
                collectedPlaylists: Array(collectedPlaylistIDs),
                recent: recentSongIDs,
                recentAt: recentAt,
                repeatMode: repeatMode.rawValue,
                appearance: appearance.rawValue,
                queueIDs: queue.map { $0.id },
                queueCurrentID: currentSong?.id
            )
        )
    }

    private func rememberPlayed(_ song: Song) {
        let next = LibraryStorage.pushingRecent(song.id, into: recentSongIDs)
        recentSongIDs = next
        recentAt[song.id] = Date().timeIntervalSince1970
        // 只保留还在列表里的时间戳
        recentAt = recentAt.filter { next.contains($0.key) }
        persist()
    }

    // MARK: - 播放队列

    /// 当前歌在队列里的位置
    var currentIndexInQueue: Int? {
        guard let id = currentSong?.id else { return nil }
        return queue.firstIndex(where: { $0.id == id })
    }

    /// 接下来要放的歌
    var upNext: [Song] {
        guard let idx = currentIndexInQueue else { return queue }
        let start = idx + 1
        return start < queue.count ? Array(queue[start...]) : []
    }

    /// 加到队尾（没有在播的话就直接播它）
    func enqueue(_ song: Song) {
        if currentSong == nil {
            play(song)
            return
        }
        guard !queue.contains(where: { $0.id == song.id }) else {
            show(toast: "已经在队列里了")
            return
        }
        queue.append(song)
        show(toast: "已加入播放队列")
    }

    /// 批量加入队尾（不打断当前播放）
    @discardableResult
    func enqueue(contentsOf songs: [Song]) -> Int {
        guard !songs.isEmpty else { return 0 }
        if currentSong == nil {
            play(songs[0], queue: songs)
            return songs.count
        }

        var added = 0
        for song in songs where !queue.contains(where: { $0.id == song.id }) {
            queue.append(song)
            added += 1
        }

        show(toast: added > 0 ? "已加入 \(added) 首到播放队列" : "这些歌已经在队列里了")
        return added
    }

    func playAtQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        play(queue[index])
    }

    /// 下一首播放：插到当前歌后面
    func playNext(_ song: Song) {
        queue.removeAll { $0.id == song.id }
        if let idx = currentIndexInQueue {
            queue.insert(song, at: min(idx + 1, queue.count))
        } else {
            queue.insert(song, at: 0)
        }
        show(toast: "已设为下一首播放")
    }

    /// 上下移动；offset 可以是任意值（拖拽排序按行数算位移）
    func moveInQueue(id: String, by offset: Int) {
        guard let idx = queue.firstIndex(where: { $0.id == id }) else { return }
        let target = max(0, min(queue.count - 1, idx + offset))
        guard target != idx else { return }
        let moved = queue.remove(at: idx)
        queue.insert(moved, at: target)
    }

    /// 移出队列；如果移的正好是当前歌，就顺势播下一首
    func removeFromQueue(id: String) {
        guard let idx = queue.firstIndex(where: { $0.id == id }) else { return }
        let removingCurrent = queue[idx].id == currentSong?.id
        queue.remove(at: idx)

        guard removingCurrent else { return }

        if queue.indices.contains(idx) {
            play(queue[idx])
        } else if let first = queue.first {
            play(first)
        } else {
            pause()
            currentSong = nil
            elapsed = 0
            duration = 1
        }
    }

    /// List.onMove 用：只在「待播」这一段里移动，不碰当前歌
    /// 整条队列重排（跨"当前歌"也可以，当前歌那一行自己锁住）
    func moveQueue(from source: IndexSet, to destination: Int) {
        queue.move(fromOffsets: source, toOffset: destination)
    }

    func moveUpNext(from source: IndexSet, to destination: Int) {
        guard let currentIdx = currentIndexInQueue else { return }
        let base = currentIdx + 1
        guard base < queue.count else { return }

        var tail = Array(queue[base...])
        tail.move(fromOffsets: source, toOffset: destination)

        var next = queue
        next.replaceSubrange(base..., with: tail)
        queue = next
    }

    /// 清空待播（保留当前这首）
    func clearUpNext() {
        guard let idx = currentIndexInQueue else { return }
        queue = Array(queue.prefix(idx + 1))
        show(toast: "已清空待播列表")
    }

    // MARK: - Toast

    func show(toast text: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toast = text }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self?.toast = nil }
        }
    }

    // MARK: - 音频载入

    private func load(_ song: Song) {
        teardownAudio()
        attemptedFallbackForSong = nil
        if song.id.hasPrefix("mf-") { fetchLyricsIfNeeded(song) }
        applyCachedLXAssets(to: song)

        // 优先级：本地下载 > 调试台缓存的直链 > 自带直链 > 第三方 JS 音源 > 演示时钟
        if let local = DownloadManager.shared.localURL(for: song.id) {
            startPlayer(url: local)
            return
        }
        if let cached = LinkCache.shared.url(for: song.id) {
            startPlayer(url: cached)
            return
        }
        if let url = song.audioURL {
            startPlayer(url: url)
            return
        }
        // 外部歌（MusicFree）：优先问插件重新解析
        if song.id.hasPrefix("mf-"),
           let record = ExternalLibrary.shared.record(id: song.id),
           let pluginID = record.mfPluginID,
           let raw = record.mfRawJSON {
            resolveWithMusicFree(song, pluginID: pluginID, rawJSON: raw)
            return
        }
        if song.jsSourceID != nil || (song.jsMusicInfo != nil && JSSourceEngine.shared.activeSource != nil) {
            resolveWithJSSource(song)
            return
        }

        // 没有音源：走演示时钟，UI 照常跑
        avPlayer = nil
        isDemoMode = true
    }

    private func startPlayer(url: URL, isFallback: Bool = false, headers: [String: String] = [:]) {
        teardownAudio()
        isDemoMode = false

        // 有些音源要求 Referer/UA，AVURLAsset 支持透传
        let asset = headers.isEmpty
            ? AVURLAsset(url: url)
            : AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        let player = AVPlayer(playerItem: item)
        attach(player: player, item: item, isFallback: isFallback)
    }

    /// 挂上「当前播放器」该有的一切：状态监听、时长、进度观察
    private func attach(player: AVPlayer, item: AVPlayerItem, isFallback: Bool = false) {
        avPlayer = player
        currentItemIsFallback = isFallback

        // 直链失效（平台 token 过期最常见）→ 自动回退重解析
        statusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.handlePlaybackFailure(item) }
        }

        // 异步拿真实时长
        Task { [weak self] in
            if let d = try? await item.asset.load(.duration) {
                let secs = CMTimeGetSeconds(d)
                guard secs.isFinite, secs > 0 else { return }
                await MainActor.run { self?.duration = secs }
            }
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: tickInterval, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            let secs = CMTimeGetSeconds(time)
            guard secs.isFinite else { return }
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.elapsed = secs

                // AutoMix：快到尾巴时先把下一首淡进来
                if self.autoMixSeconds > 0, !self.isCrossfading,
                   self.duration > self.autoMixSeconds + 1,
                   secs >= self.duration - self.autoMixSeconds {
                    self.beginCrossfade()
                }

                if self.duration > 0, !self.isCrossfading,
                   secs >= self.duration - 0.2 { self.handleFinish() }
            }
        }

        if autoMixSeconds > 0 { prefetchNextForAutoMix() }
    }

    /// 外部插件（MusicFree 等）给出的歌 + 直链，直接播
    func playExternal(_ song: Song, url: URL, headers: [String: String] = [:]) {
        currentSong = song
        queue = [song]
        attemptedFallbackForSong = nil
        rememberPlayed(song)
        duration = max(1, song.duration)
        elapsed = 0
        startPlayer(url: url, headers: headers)
        resume()
        isPlayerPresented = true
        if song.id.hasPrefix("mf-") { fetchLyricsIfNeeded(song) }
        applyCachedLXAssets(to: song)
        show(toast: "正在播放《\(song.title)》")
    }

    /// 调试台用：拿一条直链直接试听（占住播放器，但不进播放历史）
    func audition(url: URL, title: String = "音源试听") {
        let song = Song(
            id: "audition-\(UUID().uuidString.prefix(8))",
            title: title,
            artist: "第三方音源",
            album: "调试台",
            duration: 180,
            cover: [Color(hex: 0x3BE87B), Color(hex: 0x1FC9C9)],
            symbol: "waveform",
            tags: ["试听"],
            likeBase: 0,
            commentBase: 0,
            shareBase: 0,
            lyrics: [
                LyricLine(time: 0, text: "音源试听 · 直链播放",
                          words: LyricsParser.distribute("音源试听 · 直链播放", from: 0, span: 4)),
                LyricLine(time: 6, text: url.absoluteString,
                          words: LyricsParser.distribute(url.absoluteString, from: 6, span: 6))
            ],
            audioURL: url
        )

        currentSong = song
        queue = [song]
        attemptedFallbackForSong = nil
        duration = max(1, song.duration)
        elapsed = 0
        startPlayer(url: url)
        resume()
        isPlayerPresented = true
        show(toast: "正在试听直链")
    }

    /// 手动重解析某首歌的直链：清缓存 → 问音源 → 写回；正在放这首就顺手换过去
    @discardableResult
    func refreshLink(for song: Song) async throws -> URL {
        let url = try await JSSourceEngine.shared.resolveMusicURL(song: song)
        LinkCache.shared.store(url, for: song.id)

        if currentSong?.id == song.id {
            duration = max(1, song.duration)
            startPlayer(url: url, isFallback: true)
            resume()
        }
        return url
    }

    // MARK: - 手动导入歌词

    /// 用户挑了一个 .lrc：解析 → 落盘 → 立刻换到当前播放上
    @discardableResult
    func applyManualLyric(_ lrc: String, songID: String) -> Int {
        let lines = LyricsParser.parse(lrc)
        guard !lines.isEmpty else { return 0 }

        LXAssetStore.shared.saveLyric(lrc, songID: songID, manual: true)

        if currentSong?.id == songID, let song = currentSong {
            currentSong = song.replacing(lyrics: lines)
        }
        if let index = queue.firstIndex(where: { $0.id == songID }) {
            queue[index] = queue[index].replacing(lyrics: lines)
        }
        return lines.count
    }

    func clearManualLyric(songID: String) {
        LXAssetStore.shared.clearLyric(songID)
        if currentSong?.id == songID, let song = currentSong {
            currentSong = song.replacing(lyrics: [])
        }
        if let index = queue.firstIndex(where: { $0.id == songID }) {
            queue[index] = queue[index].replacing(lyrics: [])
        }
    }

    // MARK: - LX 音源附带的歌词 / 封面

    /// 播放前先套上缓存过的歌词和封面
    private func applyCachedLXAssets(to song: Song) {
        let lyrics = LXAssetStore.shared.lyrics(for: song.id)
        let cover = LXAssetStore.shared.artworkURL(for: song.id)
        guard lyrics != nil || cover != nil else { return }

        let enriched = song.replacing(lyrics: lyrics ?? song.lyrics, coverURL: cover)
        if currentSong?.id == song.id { currentSong = enriched }
        if let index = queue.firstIndex(where: { $0.id == song.id }) { queue[index] = enriched }
    }

    /// 解析成功后顺手问一下 lyric / pic（音源没声明就静默跳过）
    private func fetchLXAssets(_ song: Song, sourceID: String) {
        Task { [weak self] in
            var lyrics: [LyricLine]?
            var cover: URL?

            if let raw = try? await JSSourceEngine.shared.resolveLyric(song: song, sourceID: sourceID),
               !raw.isEmpty {
                LXAssetStore.shared.saveLyric(raw, songID: song.id)
                lyrics = LyricsParser.parse(raw)
            }

            if let pic = try? await JSSourceEngine.shared.resolvePic(song: song, sourceID: sourceID),
               !pic.isEmpty, let url = URL(string: pic) {
                LXAssetStore.shared.savePic(pic, songID: song.id)
                cover = url
            }

            guard let self, lyrics != nil || cover != nil else { return }
            let base = self.currentSong?.id == song.id ? (self.currentSong ?? song) : song
            let enriched = base.replacing(lyrics: lyrics ?? base.lyrics,
                                          coverURL: cover ?? base.coverURL)
            if self.currentSong?.id == song.id { self.currentSong = enriched }
            if let index = self.queue.firstIndex(where: { $0.id == song.id }) { self.queue[index] = enriched }
        }
    }

    // MARK: - 外部歌歌词

    /// 外部歌没有歌词时问插件要一次，拿到就写进 ExternalLibrary 缓存
    private func fetchLyricsIfNeeded(_ song: Song) {
        guard song.lyrics.isEmpty else { return }
        guard !LXAssetStore.shared.isManual(song.id) else { return }
        guard let record = ExternalLibrary.shared.record(id: song.id) else { return }

        // 已经有缓存：重建一次让 currentSong 带上
        if let cached = record.lyricsLRC, !cached.isEmpty {
            refreshLyrics(songID: song.id)
            return
        }

        guard let pluginID = record.mfPluginID, let raw = record.mfRawJSON else { return }

        Task { [weak self] in
            let music = MFMusic(id: song.id,
                                title: song.title,
                                artist: song.artist,
                                album: song.album,
                                artwork: song.coverURL?.absoluteString,
                                duration: song.duration,
                                platform: record.platform,
                                rawJSON: raw)

            // 先要普通 LRC（可能带翻译）；没有再试逐字（插件可能只实现了其中一个）
            var resolved: String?
            var translation: String?
            if let lyric = try? await MusicFreeEngine.shared.lyric(pluginID: pluginID, music: music),
               !lyric.main.isEmpty {
                resolved = lyric.main
                translation = lyric.translation
            } else if let word = try? await MusicFreeEngine.shared.wordByWordLyric(pluginID: pluginID, music: music),
                      !word.isEmpty {
                resolved = word
            }
            guard let resolved else { return }

            ExternalLibrary.shared.updateLyrics(id: song.id, lrc: resolved, translated: translation)
            self?.refreshLyrics(songID: song.id)
        }
    }

    /// 歌词到了之后把 currentSong / 队列里那份换掉（不重新 load，不打断播放）
    private func refreshLyrics(songID: String) {
        guard let updated = ExternalLibrary.shared.song(id: songID) else { return }
        if currentSong?.id == songID { currentSong = updated }
        if let index = queue.firstIndex(where: { $0.id == songID }) { queue[index] = updated }
    }

    /// 外部歌重播：拿存下来的 rawMusicItem 再问一次 MusicFree 插件
    private func resolveWithMusicFree(_ song: Song, pluginID: String, rawJSON: String) {
        Task { [weak self] in
            let result = await PlaybackSourceResolver.resolve(song: song,
                                                             quality: PlaybackSettings.shared.quality)
            guard let self, self.currentSong?.id == song.id else { return }
            switch result {
            case .success(let playback):
                self.startPlayer(url: playback.url, headers: playback.headers)
                self.resume()
                self.fetchLyricsIfNeeded(song)
                self.show(toast: "已重新解析播放")
            case .failure(let error):
                self.avPlayer = nil
                self.show(toast: "插件解析失败：\(error.localizedDescription)")
            }
        }
    }

    /// 播放失败：判断是直链过期还是彻底没戏，能救就回退一次
    private func handlePlaybackFailure(_ item: AVPlayerItem) {
        guard let song = currentSong else { return }
        guard avPlayer?.currentItem === item else { return }   // 已经在播别的了
        guard !song.id.hasPrefix("audition-") else {
            show(toast: "这条试听直链放不了")
            return
        }

        if attemptedFallbackForSong == song.id {
            // 回退后的那条也挂了，别再重试，给个明确提示就好
            if currentItemIsFallback {
                show(toast: "音源返回的直链也放不了")
            }
            return
        }
        attemptedFallbackForSong = song.id

        let hadCached = LinkCache.shared.url(for: song.id) != nil
        if hadCached { LinkCache.shared.remove(song.id) }

        guard song.jsSourceID != nil || JSSourceEngine.shared.activeSource != nil else {
            show(toast: hadCached ? "直链已失效（没有可用音源，无法回退）" : "这条直链放不了")
            return
        }

        show(toast: hadCached ? "直链已失效，正在重新解析…" : "直链打不开，交给音源重新解析…")
        resolveWithJSSource(song, isRetry: true)
    }

    /// 没有直链的歌：交给第三方 JS 音源解析出可播放地址
    /// 统一走 PlaybackSourceResolver：多源并行竞速 + 直链探测 + 失败记忆
    private func resolveWithJSSource(_ song: Song, isRetry: Bool = false) {
        Task { [weak self] in
            let result = await PlaybackSourceResolver.resolve(song: song,
                                                             quality: PlaybackSettings.shared.quality,
                                                             force: isRetry)
            guard let self, self.currentSong?.id == song.id else { return }
            switch result {
            case .success(let playback):
                self.duration = max(1, song.duration)
                if isRetry { LinkCache.shared.store(playback.url, for: song.id) }
                self.startPlayer(url: playback.url, isFallback: isRetry, headers: playback.headers)
                self.resume()   // startPlayer 只建播放器，按下 play 走这里
                if let lxID = playback.sourceID.hasPrefix("lx:") ? String(playback.sourceID.dropFirst(3)) : nil {
                    self.fetchLXAssets(song, sourceID: lxID)
                }
                if isRetry {
                    self.show(toast: "已重新解析并更新直链")
                } else if let quality = playback.quality, quality != PlaybackSettings.shared.quality {
                    self.show(toast: "音源实际给的是 \(quality.shortName)")
                } else {
                    self.show(toast: "音源已解析")
                }
            case .failure(let error):
                self.avPlayer = nil
                self.show(toast: isRetry
                          ? "回退失败：\(error.localizedDescription)"
                          : "音源解析失败：\(error.localizedDescription)")
            }
        }
    }

    private func teardownAudio() {
        if avPlayer == nil { isDemoMode = false }
        cancelCrossfade()
        statusObservation?.invalidate()
        statusObservation = nil
        currentItemIsFallback = false

        if let observer = timeObserver, let p = avPlayer {
            p.removeTimeObserver(observer)
        }
        timeObserver = nil
        avPlayer?.pause()
        avPlayer = nil
    }

    // MARK: - 演示时钟

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard isPlaying, avPlayer == nil, currentSong != nil else { return }
        elapsed += tickInterval
        if elapsed >= duration {
            elapsed = duration
            handleFinish()
        }
    }

    private func handleFinish() {
        if stopAfterCurrent {
            stopAfterCurrent = false
            pause()
            show(toast: "这首播完了，已停止")
            return
        }
        switch repeatMode {
        case .single:
            seek(toFraction: 0)
            resume()
        case .list, .shuffle:
            next()
        }
    }
}
