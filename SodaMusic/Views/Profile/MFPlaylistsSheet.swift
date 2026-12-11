//
//  MFPlaylistsSheet.swift
//  登录用户的歌单：列表 → 歌单详情 → 直接播
//

import SwiftUI

struct MFPlaylistsSheet: View {
    let plugin: MFPlugin

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var sheets: [MFSheet] = []
    @State private var isLoading = true
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Soda.bg.ignoresSafeArea()

                if isLoading {
                    VStack(spacing: 10) {
                        ProgressView().tint(Soda.accent)
                        Text("正在读取你的歌单…")
                            .font(.soda(12))
                            .foregroundStyle(Soda.textTertiary)
                    }
                } else if let errorText {
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(Soda.textTertiary.opacity(0.6))
                        Text(errorText)
                            .font(.soda(12))
                            .foregroundStyle(Soda.textSecond)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                        Button("重试") { Task { await load() } }
                            .font(.soda(12.5, .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Soda.accent))
                    }
                } else if sheets.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(Soda.textTertiary.opacity(0.6))
                        Text("这个账号下没有歌单")
                            .font(.soda(12.5))
                            .foregroundStyle(Soda.textTertiary)
                    }
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(sheets) { sheet in
                                NavigationLink(value: sheet) {
                                    row(sheet)
                                }
                                .buttonStyle(.plain)
                                Divider().overlay(Soda.divider).padding(.leading, 84)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .navigationTitle("我的歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .font(.soda(12.5, .semibold))
                        .foregroundStyle(Soda.textSecond)
                }
            }
            .navigationDestination(for: MFSheet.self) { sheet in
                MFSheetDetailView(plugin: plugin, sheet: sheet)
                    .environmentObject(player)
            }
            .onChange(of: player.isPlayerPresented) { _, presented in
                if presented { dismiss() }
            }
        }
        .task { await load() }
    }

    private func row(_ sheet: MFSheet) -> some View {
        HStack(spacing: 12) {
            cover(sheet)
            VStack(alignment: .leading, spacing: 4) {
                Text(sheet.title)
                    .font(.soda(14.5, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if !sheet.artist.isEmpty {
                        Text(sheet.artist)
                            .font(.soda(11.5))
                            .foregroundStyle(Soda.textTertiary)
                            .lineLimit(1)
                    }
                    if sheet.worksNum > 0 {
                        Text("· \(sheet.worksNum) 首")
                            .font(.soda(11))
                            .foregroundStyle(Soda.textTertiary.opacity(0.75))
                    }
                }
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func cover(_ sheet: MFSheet) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: MFBridge.paletteColors(for: sheet.title),
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            if let raw = sheet.artwork, let url = URL(string: raw) {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func load() async {
        isLoading = true
        errorText = nil
        do {
            sheets = try await MusicFreeEngine.shared.userPlaylists(pluginID: plugin.id)
        } catch {
            if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                MFAccountStore.shared.markExpired(plugin.id)
                errorText = "登录已过期，回上一页点「重新登录」"
            } else {
                errorText = error.localizedDescription
            }
        }
        isLoading = false
    }
}

// MARK: - 歌单详情

struct MFSheetDetailView: View {
    let plugin: MFPlugin
    let sheet: MFSheet

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var tracks: [MFMusic] = []
    @State private var isLoading = true
    @State private var errorText: String?
    @State private var playingID: String?
    @State private var downloadNote: String?
    @State private var isDownloading = false

    var body: some View {
        ZStack {
            Soda.bg.ignoresSafeArea()

            if isLoading {
                ProgressView().tint(Soda.accent)
            } else if let errorText {
                VStack(spacing: 10) {
                    Text(errorText)
                        .font(.soda(12))
                        .foregroundStyle(Soda.textSecond)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                    Button("重试") { Task { await load() } }
                        .font(.soda(12.5, .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Soda.accent))
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        actionBar
                        ForEach(tracks) { music in
                            trackRow(music)
                            Divider().overlay(Soda.divider).padding(.leading, 74)
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
        .navigationTitle(sheet.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var actionBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    playAll()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                        Text("播放全部").font(.soda(13, .bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.accent))
                }
                .buttonStyle(BounceButtonStyle())

                Button {
                    enqueueAll()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "text.badge.plus").font(.system(size: 11, weight: .bold))
                        Text("入队").font(.soda(12.5, .semibold))
                    }
                    .foregroundStyle(Soda.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.07)))
                }
                .buttonStyle(BounceButtonStyle())

                Button {
                    downloadAll()
                } label: {
                    HStack(spacing: 5) {
                        if isDownloading {
                            ProgressView().tint(Soda.textPrimary).scaleEffect(0.6)
                        } else {
                            Image(systemName: "arrow.down.circle").font(.system(size: 12, weight: .bold))
                        }
                        Text(isDownloading ? (downloadNote ?? "…") : "下载")
                            .font(.soda(12.5, .semibold))
                    }
                    .foregroundStyle(Soda.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.07)))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(isDownloading)
            }

            HStack(spacing: 6) {
                Text("\(tracks.count) 首").font(.soda(11)).foregroundStyle(Soda.textTertiary)
                if !isDownloading, let downloadNote {
                    Text("· \(downloadNote)").font(.soda(11)).foregroundStyle(Soda.textTertiary)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private func playAll() {
        let songs = tracks.map { MFBridge.register($0, pluginID: plugin.id) }
        guard let first = songs.first else { return }
        player.play(first, queue: songs)
        player.isPlayerPresented = true
    }

    private func enqueueAll() {
        let songs = tracks.map { MFBridge.register($0, pluginID: plugin.id) }
        player.enqueue(contentsOf: songs)
    }

    private func downloadAll() {
        guard !isDownloading, !tracks.isEmpty else { return }
        isDownloading = true
        downloadNote = "0/\(tracks.count)"

        let items = tracks
        let pluginID = plugin.id
        let total = items.count

        Task {
            var started = 0
            var skipped = 0
            var failed = 0
            var needsWiFi = false

            for (index, music) in items.enumerated() {
                let songID = MFBridge.songID(for: music)
                if DownloadManager.shared.isDownloaded(songID) {
                    skipped += 1
                    continue
                }
                do {
                    let source = try await MusicFreeEngine.shared.mediaSource(pluginID: pluginID, music: music)
                    var song = MFBridge.register(music, pluginID: pluginID)
                    song.audioURL = source.url
                    let result = DownloadManager.shared.start(song, headers: source.headers)
                    if case .needsWiFi = result {
                        needsWiFi = true
                        break
                    }
                    started += 1
                } catch {
                    failed += 1
                }
                downloadNote = "\(index + 1)/\(total)"
            }

            isDownloading = false
            var parts: [String] = []
            if started > 0 { parts.append("已加入 \(started) 首") }
            if skipped > 0 { parts.append("跳过 \(skipped) 首") }
            if failed > 0 { parts.append("失败 \(failed) 首") }
            if needsWiFi { parts.append("需要 Wi-Fi") }
            downloadNote = parts.isEmpty ? "没有需要下载的" : parts.joined(separator: " · ")
            player.show(toast: downloadNote ?? "")
        }
    }

    private func trackRow(_ music: MFMusic) -> some View {
        Button {
            play(music)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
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
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(music.title)
                        .font(.soda(14.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    Text(music.artist.isEmpty ? "未知歌手" : music.artist)
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if playingID == music.id {
                    ProgressView().tint(Soda.accent).scaleEffect(0.7)
                } else {
                    Text(music.duration > 0 ? TimeFmt.mmss(music.duration) : "")
                        .font(.soda(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(Soda.textTertiary.opacity(0.7))
                    Image(systemName: "play.circle")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(Soda.textSecond)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                let song = MFBridge.register(music, pluginID: plugin.id)
                player.toggleLike(song)
            } label: {
                Label(player.likedIDs.contains(MFBridge.songID(for: music)) ? "取消喜欢" : "喜欢",
                      systemImage: "heart")
            }
            Button {
                player.enqueue(MFBridge.register(music, pluginID: plugin.id))
            } label: {
                Label("加入播放队列", systemImage: "text.badge.plus")
            }
        }
    }

    private func load() async {
        isLoading = true
        errorText = nil
        do {
            tracks = try await MusicFreeEngine.shared.sheetMusic(pluginID: plugin.id, sheetJSON: sheet.rawJSON)
            if tracks.isEmpty { errorText = "这个歌单读不出歌曲" }
        } catch {
            if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                MFAccountStore.shared.markExpired(plugin.id)
                errorText = "登录已过期，回上一页点「重新登录」"
            } else {
                errorText = error.localizedDescription
            }
        }
        isLoading = false
    }

    private func play(_ music: MFMusic) {
        playingID = music.id
        Task {
            do {
                let source = try await MusicFreeEngine.shared.mediaSource(pluginID: plugin.id, music: music)
                let song = MFBridge.register(music, pluginID: plugin.id)
                player.playExternal(song, url: source.url, headers: source.headers)
            } catch {
                if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                    MFAccountStore.shared.markExpired(plugin.id)
                    player.show(toast: "登录已过期，请重新登录后再播")
                } else {
                    player.show(toast: error.localizedDescription)
                }
            }
            playingID = nil
        }
    }
}
