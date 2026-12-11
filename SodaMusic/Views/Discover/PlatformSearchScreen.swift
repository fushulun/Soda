//
//  PlatformSearchScreen.swift
//  平台搜歌：直接搜网易云 / QQ / 酷狗的公开接口，点一条就能播
//
//  这条路不依赖音源有没有 search：
//  平台上搜到 ID → 拼成 musicInfo → 交给洛雪脚本要直链 → 探测 → 播。
//

import SwiftUI

struct PlatformSearchScreen: View {
    var keyword: String = ""

    @EnvironmentObject private var player: AudioPlayerManager
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var hits: [PlatformHit] = []
    @State private var isSearching = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var playingKey: String?

    private var hasSource: Bool { JSSourceEngine.shared.activeSource != nil }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    searchBar

                    if isSearching {
                        loading
                    } else if !hits.isEmpty {
                        list
                    } else {
                        hint
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .onAppear {
            if query.isEmpty, !keyword.isEmpty {
                query = keyword
                schedule(keyword)
            }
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
            Text("平台搜歌")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(hasSource
                 ? "搜网易 / QQ / 酷狗，点一条直接用当前音源播放"
                 : "还没启用音源：先去「我的 → 音源管理」导入一个")
                .font(.soda(11.5))
                .foregroundStyle(hasSource ? Soda.textTertiary : Soda.star)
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
                TextField("歌名 / 歌手", text: $query)
                    .font(.soda(13))
                    .foregroundStyle(Soda.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { run() }
                    .onChange(of: query) { _, value in schedule(value) }
                if !query.isEmpty {
                    Button {
                        query = ""
                        hits = []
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
            .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var loading: some View {
        VStack(spacing: 8) {
            ProgressView().tint(Soda.accent)
            Text("正在搜网易 / QQ / 酷狗…")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(hits.enumerated()), id: \.offset) { index, hit in
                Button {
                    play(hit)
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Soda.brandGradient)
                                .frame(width: 42, height: 42)
                            if playingKey == key(hit) {
                                ProgressView().tint(.black.opacity(0.7)).scaleEffect(0.7)
                            } else {
                                Image(systemName: "music.note")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.black.opacity(0.7))
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(hit.title)
                                .font(.soda(13.5, .semibold))
                                .foregroundStyle(Soda.textPrimary)
                                .lineLimit(1)
                            Text(subtitle(hit))
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.textTertiary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        Text(platformName(hit.platform))
                            .font(.soda(9, .bold))
                            .foregroundStyle(Soda.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Soda.accent.opacity(0.12)))

                        Image(systemName: "play.circle")
                            .font(.system(size: 19, weight: .light))
                            .foregroundStyle(Soda.textTertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < hits.count - 1 {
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

    private var hint: some View {
        VStack(spacing: 10) {
            Image(systemName: errorText == nil ? "globe.asia.australia" : "exclamationmark.triangle")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text(errorText ?? "输入一首真歌的名字试试（比如「晴天」）\n结果会来自网易云 / QQ / 酷狗")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private func subtitle(_ hit: PlatformHit) -> String {
        var parts: [String] = []
        if !hit.artist.isEmpty { parts.append(hit.artist) }
        if hit.duration > 1 { parts.append(TimeFmt.mmss(hit.duration)) }
        return parts.joined(separator: " · ")
    }

    private func platformName(_ key: String) -> String {
        switch key {
        case "wy": return "网易"
        case "tx": return "QQ"
        case "kg": return "酷狗"
        default:   return key.uppercased()
        }
    }

    private func key(_ hit: PlatformHit) -> String {
        "\(hit.platform)-\(hit.title)-\(hit.artist)"
    }

    // MARK: 搜索

    private func schedule(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else {
            hits = []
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
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        searchTask = Task { await perform(trimmed) }
    }

    private func perform(_ text: String) async {
        isSearching = true
        errorText = nil
        let found = await PlatformSearch.searchAll(keyword: text)
        hits = found
        if found.isEmpty { errorText = "没搜到，换个关键词试试" }
        isSearching = false
    }

    // MARK: 播放

    private func play(_ hit: PlatformHit) {
        guard let source = JSSourceEngine.shared.activeSource else {
            errorText = "先去「我的 → 音源管理」启用一个音源"
            return
        }

        guard let data = try? JSONSerialization.data(withJSONObject: hit.musicInfo),
              let json = String(data: data, encoding: .utf8) else { return }

        playingKey = key(hit)

        let song = Song(
            id: "ps-\(hit.platform)-\(hit.musicInfo["songmid"] as? String ?? UUID().uuidString)",
            title: hit.title,
            artist: hit.artist.isEmpty ? "未知歌手" : hit.artist,
            album: hit.platform.uppercased(),
            duration: max(30, hit.duration),
            cover: Self.palette(hit.title),
            symbol: "music.note",
            tags: [hit.platform],
            likeBase: 0,
            commentBase: 0,
            shareBase: 0,
            lyrics: [],
            audioURL: nil,
            coverURL: nil,
            jsSourceID: source.id,
            jsSourceKey: hit.platform,
            jsMusicInfo: json
        )

        player.play(song, queue: [song])
        player.isPlayerPresented = true

        Task {
            try? await Task.sleep(for: .milliseconds(800))
            playingKey = nil
        }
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
