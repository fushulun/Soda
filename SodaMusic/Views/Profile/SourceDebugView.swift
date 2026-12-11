//
//  SourceDebugView.swift
//  音源调试台：手填 musicInfo → 直接调 musicUrl → 看直链或报错
//

import SwiftUI
import UIKit

struct SourceDebugView: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var engine = JSSourceEngine.shared
    @Environment(\.dismiss) private var dismiss

    @State private var sourceID: String = ""
    @State private var sourceKey: String = ""
    @State private var quality: String = "320k"
    @State private var musicInfoText: String = SourceDebugView.template
    @State private var result: String?
    @State private var resolvedURL: URL?
    @State private var isRunning = false
    @State private var keyword = ""
    @State private var searchResults: [LXMusic] = []
    @State private var isSearching = false
    @State private var searchNote: String?

    static let template = """
    {
      "songmid": "填平台的歌曲 ID",
      "name": "歌名",
      "singer": "歌手"
    }
    """

    private var sources: [JSSource] { engine.sources }

    /// 存直链的目标歌（试听用的临时歌不算）
    private var targetSong: Song? {
        guard let song = player.currentSong, !song.id.hasPrefix("audition-") else { return nil }
        return song
    }

    private var currentSource: JSSource? {
        sources.first { $0.id == sourceID } ?? sources.first
    }

    private var caps: [SourceCapability] { currentSource?.capabilities ?? [] }

    private var qualities: [String] {
        caps.first { $0.id == sourceKey }?.qualities ?? ["128k", "320k", "flac"]
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if sources.isEmpty {
                        emptyState
                    } else {
                        sourcePicker
                        platformPicker
                        qualityPicker
                        searchSection
                        musicInfoEditor
                        actions()
                        resultBox
                    }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
        .onAppear { syncSelection() }
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("音源调试台")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("手填 musicInfo，直接问这个源要直链")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Soda.textSecond)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Soda.ink(0.08)))
                }
                .buttonStyle(BounceButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            Divider().overlay(Soda.divider)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "curlybraces")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Soda.textTertiary)
            Text("先导入一个 .js 音源再来调试")
                .font(.soda(12.5, .medium))
                .foregroundStyle(Soda.textSecond)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    // MARK: 选择器

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            label("音源")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(sources) { item in
                        chip(item.name, selected: (currentSource?.id == item.id)) {
                            sourceID = item.id
                            syncSelection()
                        }
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    @ViewBuilder
    private var platformPicker: some View {
        if !caps.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                label("平台")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(caps) { cap in
                            chip(cap.name, selected: sourceKey == cap.id) {
                                sourceKey = cap.id
                                quality = cap.qualities.first ?? "320k"
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
        }
    }

    private var qualityPicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            label("码率")
            HStack(spacing: 7) {
                ForEach(qualities, id: \.self) { item in
                    chip(item, selected: quality == item) { quality = item }
                }
            }
        }
    }

    private var musicInfoEditor: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                label("musicInfo（JSON）")
                Spacer()
                Button {
                    fillFromCurrentSong()
                } label: {
                    Text("填入当前歌曲")
                        .font(.soda(10.5, .semibold))
                        .foregroundStyle(Soda.accent)
                }
                .buttonStyle(.plain)
            }

            TextEditor(text: $musicInfoText)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Soda.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 150)
                .background(Soda.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
                )
        }
    }

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("源内搜索（需要音源声明 search）")

            HStack(spacing: 8) {
                TextField("歌手 / 歌名", text: $keyword)
                    .font(.soda(12.5))
                    .foregroundStyle(Soda.textPrimary)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Soda.ink(0.05)))

                Button {
                    runSearch()
                } label: {
                    HStack(spacing: 5) {
                        if isSearching {
                            ProgressView().tint(.black).scaleEffect(0.6)
                        }
                        Text(isSearching ? "…" : "搜索")
                            .font(.soda(12, .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Soda.accent))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(isSearching || keyword.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if let searchNote {
                Text(searchNote)
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
                    .lineSpacing(2)
            }

            if !searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(searchResults) { item in
                        Button {
                            musicInfoText = item.rawJSON
                            if !item.platformKey.isEmpty { sourceKey = item.platformKey }
                            result = nil
                            player.show(toast: "已填入 \(item.title)")
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.soda(12.5, .semibold))
                                        .foregroundStyle(Soda.textPrimary)
                                        .lineLimit(1)
                                    Text(item.artist.isEmpty ? "未知歌手" : item.artist)
                                        .font(.soda(10.5))
                                        .foregroundStyle(Soda.textTertiary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Text(item.platformKey)
                                    .font(.soda(9.5, .semibold))
                                    .foregroundStyle(Soda.textTertiary)
                            }
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if item.id != searchResults.last?.id {
                            Divider().overlay(Soda.divider)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Soda.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func runSearch() {
        let query = keyword.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, !sourceID.isEmpty else { return }

        isSearching = true
        searchNote = nil
        searchResults = []

        Task {
            do {
                let list = try await JSSourceEngine.shared.search(sourceID: sourceID,
                                                                  sourceKey: sourceKey.isEmpty ? nil : sourceKey,
                                                                  keyword: query)
                searchResults = list
                searchNote = list.isEmpty ? "没搜到结果" : "点一条把它填进 musicInfo"
            } catch {
                searchNote = error.localizedDescription
            }
            isSearching = false
        }
    }

    private func actions() -> some View {
        HStack(spacing: 10) {
            Button(action: run) {
                HStack(spacing: 6) {
                    if isRunning {
                        ProgressView().tint(.black).scaleEffect(0.7)
                    } else {
                        Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold))
                    }
                    Text(isRunning ? "解析中…" : "解析")
                        .font(.soda(13.5, .bold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(isRunning || sources.isEmpty)

            Button {
                musicInfoText = Self.template
                result = nil
            } label: {
                Text("重置")
                    .font(.soda(13, .medium))
                    .foregroundStyle(Soda.textSecond)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Soda.ink(0.06)))
            }
            .buttonStyle(BounceButtonStyle())
        }
    }

    @ViewBuilder
    private var resultBox: some View {
        if let result {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(result.hasPrefix("✅") ? "解析成功" : "解析失败")
                        .font(.soda(12, .bold))
                        .foregroundStyle(result.hasPrefix("✅") ? Soda.accent : Soda.like)

                    Spacer()

                    if let url = resolvedURL {
                        Button {
                            player.audition(url: url, title: "\(currentSource?.name ?? "音源") 试听")
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill").font(.system(size: 9, weight: .bold))
                                Text("试听").font(.soda(11.5, .bold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Soda.accent))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }

                    if result.hasPrefix("✅") {
                        Button {
                            UIPasteboard.general.string = result.replacingOccurrences(of: "✅ ", with: "")
                            player.show(toast: "已复制直链")
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "doc.on.doc").font(.system(size: 9, weight: .bold))
                                Text("复制").font(.soda(10.5, .semibold))
                            }
                            .foregroundStyle(Soda.textSecond)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let url = resolvedURL {
                    HStack(spacing: 8) {
                        if let song = targetSong {
                            Button {
                                LinkCache.shared.store(url, for: song.id)
                                player.show(toast: "已存给《\(song.title)》，下次直接播放")
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "link.badge.plus").font(.system(size: 10, weight: .bold))
                                    Text("存为《\(song.title)》的直链").font(.soda(11.5, .semibold))
                                }
                                .foregroundStyle(Soda.textPrimary)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Soda.ink(0.07)))
                                .overlay(Capsule().strokeBorder(Soda.ink(0.08), lineWidth: 0.6))
                            }
                            .buttonStyle(BounceButtonStyle())
                        } else {
                            Text("先播一首正式歌曲，才能把直链存给它")
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.textTertiary)
                        }
                        Spacer()
                    }
                }

                Text(result)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Soda.textPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Soda.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .transition(.opacity)
        }
    }

    // MARK: 小组件

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.soda(11, .semibold))
            .foregroundStyle(Soda.textTertiary)
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.soda(11.5, .semibold))
                .foregroundStyle(selected ? .black : Soda.textSecond)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(selected ? Soda.accent : Soda.ink(0.07)))
                .overlay(Capsule().strokeBorder(Soda.ink(0.06), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
    }

    // MARK: 逻辑

    private func syncSelection() {
        guard let source = currentSource else { return }
        if sourceID.isEmpty { sourceID = source.id }

        let platformIDs = (source.capabilities ?? []).map(\.id)
        if sourceKey.isEmpty || !platformIDs.contains(sourceKey) {
            sourceKey = platformIDs.first ?? "kw"
        }
        let list = source.capabilities?.first(where: { $0.id == sourceKey })?.qualities ?? qualities
        if !list.contains(quality) { quality = list.first ?? "320k" }
    }

    private func fillFromCurrentSong() {
        let song = player.currentSong ?? MockData.songs[0]
        let info: [String: String] = [
            "songmid": song.id,
            "name": song.title,
            "singer": song.artist
        ]
        if let data = try? JSONSerialization.data(withJSONObject: info,
                                                  options: [.prettyPrinted, .sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            musicInfoText = text
        }
    }

    private func run() {
        guard let source = currentSource else { return }

        guard let data = musicInfoText.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            withAnimation { result = "❌ musicInfo 不是合法的 JSON 对象" }
            return
        }

        isRunning = true
        result = nil
        resolvedURL = nil

        Task {
            do {
                let url = try await JSSourceEngine.shared.callMusicURL(
                    sourceID: source.id,
                    sourceKey: sourceKey,
                    quality: quality,
                    musicInfo: dict
                )
                withAnimation {
                    result = "✅ " + url
                    resolvedURL = URL(string: url)
                }
            } catch {
                withAnimation {
                    result = "❌ " + error.localizedDescription
                    resolvedURL = nil
                }
            }
            isRunning = false
        }
    }
}
