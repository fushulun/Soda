//
//  ProfileScreen.swift
//  我的页
//

import SwiftUI

struct ProfileScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var downloads = DownloadManager.shared
    @ObservedObject private var jsEngine = JSSourceEngine.shared
    @ObservedObject private var mfEngine = MusicFreeEngine.shared
    @ObservedObject private var storage = StorageManager.shared
    @ObservedObject private var accountsStore = MFAccountStore.shared
    @ObservedObject private var userPlaylists = UserPlaylistStore.shared
    @ObservedObject private var localLibrary = LocalMusicLibrary.shared
    @ObservedObject private var statsStore = ListeningStats.shared
    @ObservedObject private var cachePolicy = CachePolicy.shared

    private var cacheTotalText: String {
        let links = cachePolicy.linkLimit == 0 ? "∞" : "\(cachePolicy.linkLimit) 条"
        let assets = cachePolicy.assetLimit == 0 ? "∞" : "\(cachePolicy.assetLimit) 首"
        return "\(links) / \(assets)"
    }

    private var accountsSummary: String {
        let total = mfEngine.plugins.count
        guard total > 0 else { return "未导入" }
        let logged = mfEngine.plugins.filter { accountsStore.isLoggedIn($0.id) }.count
        return "\(logged)/\(total)"
    }

    /// 一个 cover 承载多个目的地，避免多个 fullScreenCover 互相抢
    @State private var route: ProfileRoute?
    @State private var showAutoMixOptions = false
    @State private var showQualityOptions = false
    @State private var showMixOptions = false
    @State private var playlistsPlugin: MFPlugin?
    @State private var sheetTarget: PlaylistTarget?
    @State private var playlistsByPlugin: [String: [MFSheet]] = [:]
    @ObservedObject private var playbackSettings = PlaybackSettings.shared

    enum ProfileRoute: String, Identifiable {
        case history, downloads, sources, musicfree, playlists, storage, accounts, myPlaylists, localMusic, stats, cacheLimit, nativeAccounts
        var id: String { rawValue }
    }

    private var recent: [Song] {
        let remembered = player.recentSongs
        return remembered.isEmpty ? Array(MockData.songs.prefix(4)) : Array(remembered.prefix(4))
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 22) {
                header
                statsRow
                favoriteCard
                accountsSection
                nativeAccountsSection
                recentSection
                settingsSection
                Color.clear.frame(height: 150)
            }
            .padding(.top, 8)
        }
        .background(Soda.bg.ignoresSafeArea())
        .task {
            storage.refresh()
            await loadAccountPlaylists()
        }
        .sheet(item: $playlistsPlugin) { plugin in
            MFPlaylistsSheet(plugin: plugin)
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .sheet(item: $sheetTarget) { target in
            MFSheetDetailView(plugin: target.plugin, sheet: target.sheet)
                .environmentObject(player)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .confirmationDialog("与其他应用同时播放", isPresented: $showMixOptions, titleVisibility: .visible) {
            ForEach(AudioMixMode.allCases) { mode in
                Button(mode.title + (playbackSettings.mixMode == mode ? " ✓" : "")) {
                    playbackSettings.setMixMode(mode)
                    player.show(toast: mode == .exclusive ? "已关闭同时播放" : "已开启：\(mode.title)")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(AudioMixMode.allCases.map { "\($0.title)：\($0.detail)" }.joined(separator: "\n"))
        }
        .confirmationDialog("音质偏好", isPresented: $showQualityOptions, titleVisibility: .visible) {
            ForEach(AudioQuality.allCases) { quality in
                Button(quality.title + (playbackSettings.quality == quality ? " ✓" : "")) {
                    playbackSettings.setQuality(quality)
                    player.show(toast: "音质：\(quality.title)")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只影响第三方音源的取链码率；实际能不能给到取决于音源和你的账号。")
        }
        .confirmationDialog("AutoMix 交叉淡入", isPresented: $showAutoMixOptions, titleVisibility: .visible) {
            Button("关闭") { player.setAutoMix(seconds: 0) }
            ForEach([3.0, 5.0, 8.0, 12.0], id: \.self) { seconds in
                Button("\(Int(seconds)) 秒") { player.setAutoMix(seconds: seconds) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("快到结尾时把下一首淡进来，两首歌叠着放；随机播放不参与（提前不知道下一首是谁）。")
        }
        .fullScreenCover(item: $route) { target in
            switch target {
            case .history:   HistoryScreen()
            case .downloads: DownloadsScreen()
            case .sources:   SourcesScreen()
            case .musicfree: MusicFreeScreen()
            case .playlists: CollectedPlaylistsScreen()
            case .storage:   StorageScreen()
            case .accounts:  AccountsScreen()
            case .nativeAccounts: NativeAccountsScreen()
            case .myPlaylists: UserPlaylistsScreen()
            case .localMusic: LocalMusicScreen()
            case .stats:     StatsScreen()
            case .cacheLimit: CacheLimitScreen()
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 14) {
            AvatarCircle(name: "爸爸", color: Soda.accent, size: 64)

            VStack(alignment: .leading, spacing: 5) {
                Text("爸爸")
                    .font(.soda(20, .bold))
                    .foregroundStyle(Soda.textPrimary)
                Text("汽水 ID：soda_8892")
                    .font(.soda(11.5))
                    .foregroundStyle(Soda.ink(0.38))
            }

            Spacer()

            Button {
                player.show(toast: "编辑资料")
            } label: {
                Text("编辑")
                    .font(.soda(12, .semibold))
                    .foregroundStyle(Soda.ink(0.85))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Soda.ink(0.1)))
                    .overlay(Capsule().strokeBorder(Soda.ink(0.09), lineWidth: 0.6))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 20)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            statItem("128", "关注")
            divider
            statItem("3.2w", "粉丝")
            divider
            statItem("12.6w", "获赞")
            divider
            statItem("\(player.likedIDs.count)", "喜欢")
        }
        .padding(.vertical, 14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Soda.ink(0.06), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
    }

    private var divider: some View {
        Rectangle().fill(Soda.divider).frame(width: 0.6, height: 22)
    }

    private func statItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.soda(17, .bold))
                .foregroundStyle(Soda.textPrimary)
                .contentTransition(.numericText())
            Text(label)
                .font(.soda(11))
                .foregroundStyle(Soda.ink(0.38))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 我喜欢的音乐

    private var favoriteCard: some View {
        Button {
            let liked = player.likedSongs
            guard let first = liked.first else {
                player.show(toast: "先去点几颗心，收藏会自动保存")
                return
            }
            player.play(first, queue: liked)
            player.isPlayerPresented = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Soda.brandGradient)
                        .frame(width: 56, height: 56)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.black.opacity(0.8))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("我喜欢的音乐")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("\(player.likedIDs.count) 首 · 收藏会自动保存")
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.ink(0.45))
                }

                Spacer()

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Soda.ink(0.9))
            }
            .padding(14)
            .background(
                LinearGradient(colors: [Soda.surface, Color(hex: 0x14231A)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
            )
            .padding(.horizontal, 20)
        }
        .buttonStyle(BounceButtonStyle())
    }

    // MARK: 音源账号 + 歌单

    private struct PlaylistTarget: Identifiable {
        let id: String
        let plugin: MFPlugin
        let sheet: MFSheet
    }

    private var loggedInPlugins: [MFPlugin] {
        mfEngine.plugins.filter { accountsStore.isLoggedIn($0.id) }
    }

    /// 原生四平台扫码登录入口：与插件账号分开，凭证存本机钥匙串。
    private var nativeAccountsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                route = .nativeAccounts
            } label: {
                SectionHeader(title: "原生平台账号",
                              subtitle: NativeAccountStore.shared.accounts.isEmpty
                                  ? "扫码登录网易云 / QQ / 酷狗 / 汽水"
                                  : "\(NativeAccountStore.shared.accounts.count) 个已登录")
            }
            .buttonStyle(.plain)

            Button {
                route = .nativeAccounts
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Soda.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("扫码登录并读取平台歌单")
                            .font(.soda(13, .medium))
                            .foregroundStyle(Soda.textSecond)
                        Text("不依赖音源插件，账号可分别切换")
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.textTertiary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Soda.textTertiary)
                }
                .padding(14)
                .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var accountsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                route = .musicfree
            } label: {
                SectionHeader(title: "我的音源账号",
                              subtitle: loggedInPlugins.isEmpty
                                  ? "去登录"
                                  : "\(loggedInPlugins.count) 个已登录")
            }
            .buttonStyle(.plain)

            if loggedInPlugins.isEmpty {
                Button {
                    route = .musicfree
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "person.badge.key")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Soda.textTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("还没有登录音源账号")
                                .font(.soda(13, .medium))
                                .foregroundStyle(Soda.textSecond)
                            Text("登录后这里会显示你的歌单")
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.textTertiary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Soda.textTertiary)
                    }
                    .padding(14)
                    .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
                    )
                    .padding(.horizontal, 20)
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 10) {
                    ForEach(loggedInPlugins) { plugin in
                        accountCard(plugin)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func accountCard(_ plugin: MFPlugin) -> some View {
        let account = accountsStore.account(for: plugin.id)
        let sheets = playlistsByPlugin[plugin.id] ?? []

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                avatar(for: account)
                    .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(account?.nickname ?? plugin.name)
                        .font(.soda(13.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    Text("\(platformName(plugin.platform)) · \(sheets.isEmpty ? "读歌单" : "\(sheets.count) 个歌单")")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }

                Spacer(minLength: 4)

                Button {
                    playlistsPlugin = plugin
                } label: {
                    Text("全部歌单")
                        .font(.soda(11, .semibold))
                        .foregroundStyle(Soda.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Soda.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            .padding(12)

            if !sheets.isEmpty {
                Divider().overlay(Soda.divider).padding(.leading, 12)

                ForEach(sheets.prefix(3)) { sheet in
                    Button {
                        sheetTarget = PlaylistTarget(id: "\(plugin.id)#\(sheet.id)",
                                                     plugin: plugin,
                                                     sheet: sheet)
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Soda.brandGradient.opacity(0.75))
                                    .frame(width: 32, height: 32)
                                Image(systemName: "music.note.list")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black.opacity(0.65))
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(sheet.title)
                                    .font(.soda(12, .medium))
                                    .foregroundStyle(Soda.textPrimary)
                                    .lineLimit(1)
                                Text(sheet.worksNum > 0 ? "\(sheet.worksNum) 首" : "歌单")
                                    .font(.soda(9.5))
                                    .foregroundStyle(Soda.textTertiary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Soda.textTertiary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private func avatar(for account: MFAccount?) -> some View {
        if let raw = account?.avatar, let url = URL(string: raw) {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    fallbackAvatar
                }
            }
            .clipShape(Circle())
        } else {
            fallbackAvatar
        }
    }

    private var fallbackAvatar: some View {
        Circle()
            .fill(Soda.brandGradient)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.7))
            )
    }

    private func platformName(_ key: String) -> String {
        switch key.lowercased() {
        case "netease", "wy": return "网易云"
        case "qq", "tx": return "QQ 音乐"
        case "kugou", "kg": return "酷狗"
        case "qishui", "qs": return "汽水音乐"
        case "kuwo", "kw": return "酷我"
        case "migu", "mg": return "咪咕"
        default: return key
        }
    }

    private func loadAccountPlaylists() async {
        for plugin in loggedInPlugins {
            guard playlistsByPlugin[plugin.id] == nil else { continue }
            if let sheets = try? await MusicFreeEngine.shared.userPlaylists(pluginID: plugin.id) {
                playlistsByPlugin[plugin.id] = sheets
            }
        }
    }

    // MARK: 最近播放

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                route = .history
            } label: {
                SectionHeader(title: "最近播放", subtitle: "按天分组")
            }
            .buttonStyle(.plain)
            VStack(spacing: 0) {
                ForEach(Array(recent), id: \.id) { song in
                    Button {
                        player.play(song, queue: Array(recent))
                    } label: {
                        HStack(spacing: 12) {
                            CoverArt(song: song, size: 44, corner: 11, showSymbol: true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(song.title)
                                    .font(.soda(14.5, .semibold))
                                    .foregroundStyle(player.isCurrent(song) ? Soda.accent : .white)
                                    .lineLimit(1)
                                Text(song.artist)
                                    .font(.soda(11.5))
                                    .foregroundStyle(Soda.ink(0.4))
                            }
                            Spacer()
                            if player.isCurrent(song) {
                                PlayingBars(active: player.isPlaying)
                            } else {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Soda.ink(0.3))
                                    .frame(width: 22)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(BounceButtonStyle())
                }
            }
        }
    }

    // MARK: 设置

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: "设置", trailing: nil)
            VStack(spacing: 0) {
                settingRow(icon: "waveform", title: "音质设置", value: "Hi-Res")
                settingRow(icon: "heart.text.square", title: "我的收藏",
                           value: "\(player.collectedIDs.count) 首 / \(player.collectedPlaylistIDs.count) 个歌单")
                settingRow(icon: "puzzlepiece.extension", title: "MusicFree 插件",
                           value: MusicFreeEngine.shared.plugins.isEmpty
                                ? "未安装"
                                : "\(MusicFreeEngine.shared.plugins.count) 个") {
                    route = .musicfree
                }
                settingRow(icon: "person.2", title: "账号管理",
                           value: accountsSummary) {
                    route = .accounts
                }
                settingRow(icon: "waveform.badge.magnifyingglass", title: "音质偏好",
                           value: playbackSettings.quality.shortName) {
                    showQualityOptions = true
                }
                settingRow(icon: "rectangle.on.rectangle", title: "与其他应用同时播放",
                           value: playbackSettings.mixMode == .exclusive ? "关闭" : playbackSettings.mixMode.title) {
                    showMixOptions = true
                }
                settingRow(icon: "airpodspro", title: "蓝牙时自动显示歌词",
                           value: playbackSettings.autoLyricOnExternal ? "开" : "关") {
                    playbackSettings.setAutoLyricOnExternal(!playbackSettings.autoLyricOnExternal)
                    player.show(toast: playbackSettings.autoLyricOnExternal
                                ? "接上外接设备会自动切到歌词"
                                : "已关闭自动切歌词")
                }
                settingRow(icon: "shield.lefthalf.filled", title: "过滤试听片段",
                           value: playbackSettings.filterTrialLinks ? "开" : "关") {
                    playbackSettings.setFilterTrialLinks(!playbackSettings.filterTrialLinks)
                    player.show(toast: playbackSettings.filterTrialLinks
                                ? "解析后会先探测直链，太短/码率太低直接跳过"
                                : "已关闭探测，按音源返回的原样播放")
                }
                settingRow(icon: "wifi", title: "仅 Wi-Fi 下载",
                           value: playbackSettings.wifiOnlyDownload ? "开" : "关") {
                    playbackSettings.setWiFiOnly(!playbackSettings.wifiOnlyDownload)
                    player.show(toast: playbackSettings.wifiOnlyDownload ? "已开启仅 Wi-Fi 下载" : "已关闭限制")
                }
                settingRow(icon: "arrow.left.arrow.right", title: "AutoMix 交叉淡入",
                           value: player.autoMixText) {
                    showAutoMixOptions = true
                }
                settingRow(icon: "externaldrive.badge.checkmark", title: "缓存上限",
                           value: cacheTotalText) {
                    route = .cacheLimit
                }
                settingRow(icon: "internaldrive", title: "存储空间",
                           value: ByteFmt.text(storage.totalBytes)) {
                    route = .storage
                }
                settingRow(icon: "chart.bar", title: "收听统计",
                           value: statsStore.totalSeconds > 0
                                ? DurationFmt.human(statsStore.totalSeconds)
                                : "—") {
                    route = .stats
                }
                settingRow(icon: "internaldrive.fill", title: "本地音乐",
                           value: "\(localLibrary.tracks.count) 首") {
                    route = .localMusic
                }
                settingRow(icon: "music.note.list", title: "我的歌单",
                           value: "\(userPlaylists.playlists.count) 个") {
                    route = .myPlaylists
                }
                settingRow(icon: "square.stack", title: "收藏的歌单",
                           value: "\(player.collectedPlaylistIDs.count) 个") {
                    route = .playlists
                }
                settingRow(icon: "curlybraces", title: "音源管理",
                           value: JSSourceEngine.shared.activeSource?.name ?? "未启用") {
                    route = .sources
                }
                settingRow(icon: "arrow.down.circle", title: "下载管理",
                           value: "\(downloads.finishedItems.count) 首 · \(ByteFmt.text(downloads.totalBytes))") {
                    route = .downloads
                }
                settingRow(icon: "timer", title: "定时关闭", value: "未开启")
                settingRow(icon: "circle.lefthalf.filled", title: "外观",
                           value: player.appearance.title) {
                    player.cycleAppearance()
                }
                settingRow(icon: "trash", title: "清除本地收藏", value: "重置", showChevron: false) {
                    player.resetLibrary()
                }
                settingRow(icon: "info.circle", title: "关于汽水音乐", value: "1.0.0", showChevron: false)
            }
            .padding(.vertical, 4)
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Soda.ink(0.06), lineWidth: 0.7)
            )
            .padding(.horizontal, 20)
        }
    }

    private func settingRow(icon: String,
                            title: String,
                            value: String,
                            showChevron: Bool = true,
                            action: (() -> Void)? = nil) -> some View {
        Button {
            if let action {
                action()
            } else {
                player.show(toast: title)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Soda.accent)
                    .frame(width: 26)
                Text(title)
                    .font(.soda(14))
                    .foregroundStyle(Soda.ink(0.88))
                Spacer()
                Text(value)
                    .font(.soda(12))
                    .foregroundStyle(Soda.ink(0.32))
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Soda.ink(0.22))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
        }
        .buttonStyle(BounceButtonStyle())
    }
}
