//
//  LXSearchScreen.swift
//  源内搜索：用某个音源自己的 search 找歌，点一条直接播
//
//  这是"导入音源后马上能听"的最短路径：
//  搜到 → 结果自带 musicInfo → 播放时不用再补 ID。
//

import SwiftUI

struct LXSearchScreen: View {
    let sourceID: String

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var keyword = ""
    @State private var results: [LXMusic] = []
    @State private var isSearching = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?

    private var source: JSSource? { JSSourceEngine.shared.source(id: sourceID) }

    private var searchableKeys: [SourceCapability] {
        (source?.capabilities ?? []).filter { $0.actions.contains("search") }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    searchBar

                    if isSearching {
                        loading
                    } else if !results.isEmpty {
                        list
                    } else if let errorText {
                        message(errorText, icon: "exclamationmark.triangle")
                    } else if keyword.isEmpty {
                        message(searchableKeys.isEmpty
                                ? "这个音源没有声明 search，只能靠调试台填 ID 解析"
                                : "输入歌名搜一下，点结果直接播",
                                icon: searchableKeys.isEmpty ? "slash.circle" : "magnifyingglass")
                    } else {
                        message("没搜到", icon: "questionmark.circle")
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .onDisappear { searchTask?.cancel() }
    }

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
            Text("搜歌")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(source.map { "当前音源：\($0.name)" } ?? "音源已删除")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 14)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Soda.textTertiary)
                TextField("歌名 / 歌手", text: $keyword)
                    .font(.soda(13))
                    .foregroundStyle(Soda.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit(run)
                    .onChange(of: keyword) { _, newValue in
                        schedule(newValue)
                    }
                if !keyword.isEmpty {
                    Button {
                        keyword = ""
                        results = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Soda.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Capsule().fill(Soda.ink(0.06)))

            Button {
                run()
            } label: {
                Text("搜索")
                    .font(.soda(12.5, .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var loading: some View {
        VStack(spacing: 8) {
            ProgressView().tint(Soda.accent)
            Text("正在搜 \(source?.name ?? "")…")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                Button {
                    play(item)
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Soda.brandGradient)
                                .frame(width: 42, height: 42)
                            Image(systemName: "music.note")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.black.opacity(0.7))
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.soda(13.5, .semibold))
                                .foregroundStyle(Soda.textPrimary)
                                .lineLimit(1)
                            Text(subtitle(item))
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.textTertiary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        Image(systemName: "play.circle")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(Soda.textTertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < results.count - 1 {
                    Divider().overlay(Soda.divider).padding(.leading, 68)
                }
            }
        }
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
    }

    private func subtitle(_ item: LXMusic) -> String {
        var parts: [String] = []
        if !item.artist.isEmpty { parts.append(item.artist) }
        if !item.album.isEmpty { parts.append(item.album) }
        if item.duration > 1 {
            parts.append(TimeFmt.mmss(item.duration))
        }
        return parts.joined(separator: " · ")
    }

    private func message(_ text: String, icon: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text(text)
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    // MARK: 搜索

    private func schedule(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else {
            results = []
            errorText = nil
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await perform(trimmed)
        }
    }

    private func run() {
        searchTask?.cancel()
        let trimmed = keyword.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        searchTask = Task { await perform(trimmed) }
    }

    private func perform(_ text: String) async {
        guard let source, let key = searchableKeys.first?.id else {
            errorText = "这个音源没有声明 search"
            return
        }
        isSearching = true
        errorText = nil
        do {
            let list = try await JSSourceEngine.shared.search(sourceID: source.id,
                                                              sourceKey: key,
                                                              keyword: text)
            results = list
            if list.isEmpty { errorText = nil }
        } catch {
            errorText = error.localizedDescription
            results = []
        }
        isSearching = false
    }

    // MARK: 播放

    private func play(_ item: LXMusic) {
        let song = makeSong(item)
        // 记住这次匹配，之后从历史/队列里点进来不用再搜
        LXAutoMatcher.shared.store(LXMatch(sourceID: sourceID,
                                           sourceKey: item.platformKey,
                                           musicInfoJSON: item.rawJSON,
                                           title: item.title,
                                           artist: item.artist,
                                           matchedAt: Date().timeIntervalSince1970),
                                   for: song.id)
        player.play(song, queue: results.map(makeSong))
        player.isPlayerPresented = true
    }

    private func makeSong(_ item: LXMusic) -> Song {
        Song(
            id: "lx-\(item.platformKey)-\(item.id)",
            title: item.title,
            artist: item.artist.isEmpty ? "未知歌手" : item.artist,
            album: item.album.isEmpty ? (source?.name ?? "音源") : item.album,
            duration: max(30, item.duration),
            cover: Self.palette(item.title),
            symbol: "music.note",
            tags: [item.platformKey],
            likeBase: 0,
            commentBase: 0,
            shareBase: 0,
            lyrics: [],
            audioURL: nil,
            coverURL: URL(string: item.artwork ?? ""),
            jsSourceID: sourceID,
            jsSourceKey: item.platformKey,
            jsMusicInfo: item.rawJSON
        )
    }

    private static func palette(_ text: String) -> [Color] {
        let presets: [[UInt32]] = [
            [0x3BE87B, 0x1FC9C9],
            [0x7B5CFF, 0xFF5CA8],
            [0xFF8A00, 0xFF2D55],
            [0x00C2FF, 0x0057FF],
            [0xC9A227, 0x6B4E1F]
        ]
        let index = ((text.hashValue % presets.count) + presets.count) % presets.count
        return presets[index].map { Color(hex: $0) }
    }
}
