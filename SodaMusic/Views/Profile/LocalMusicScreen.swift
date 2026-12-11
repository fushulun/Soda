//
//  LocalMusicScreen.swift
//  本地音乐：导入文件 / 播放 / 删除
//

import SwiftUI
import UniformTypeIdentifiers

struct LocalMusicScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var library = LocalMusicLibrary.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showImporter = false
    @State private var isImporting = false
    @State private var importNote: String?
    @State private var confirmClear = false
    @State private var editMode: EditMode = .inactive

    private var songs: [Song] { library.songs }

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    actionRow

                    if library.tracks.isEmpty {
                        emptyState
                    } else {
                        list
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar

            if isImporting {
                VStack(spacing: 10) {
                    ProgressView().tint(Soda.accent)
                    Text("正在读取音频信息…")
                        .font(.soda(12, .medium))
                        .foregroundStyle(Soda.textSecond)
                }
                .padding(22)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.2).ignoresSafeArea())
                .zIndex(20)
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.audio],
                      allowsMultipleSelection: true) { result in
            handleImport(result)
        }
        .alert("清空本地音乐？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("全部删除", role: .destructive) {
                library.clearAll()
                player.show(toast: "已清空本地音乐")
            }
        } message: {
            Text("会删掉已导入的音频文件和封面，不可恢复。")
        }
    }

    // MARK: 顶栏 / 头部

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "plus", size: 36) { showImporter = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("本地音乐")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("从「文件」App 导入 mp3 / m4a / flac / wav，会自动读标题、歌手和封面")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 14)
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                guard let first = songs.first else { return }
                player.play(first, queue: songs)
                player.isPlayerPresented = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                    Text("播放全部").font(.soda(13, .bold))
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 20)
                .padding(.vertical, 11)
                .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(songs.isEmpty)

            if !library.tracks.isEmpty {
                Button {
                    editMode = editMode == .active ? .inactive : .active
                } label: {
                    Text(editMode == .active ? "完成" : "排序")
                        .font(.soda(12.5, .semibold))
                        .foregroundStyle(Soda.textSecond)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Soda.ink(0.06)))
                }
                .buttonStyle(BounceButtonStyle())
            }

            Spacer()

            if !library.tracks.isEmpty {
                Text("\(library.tracks.count) 首 · \(ByteFmt.text(library.totalBytes))")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "internaldrive")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有导入本地音乐")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("点右上角 +，从「文件」里挑几首\n文件会复制进 App 沙盒，删掉原文件也能播")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(library.tracks.enumerated()), id: \.element.id) { index, track in
                row(track, index: index)
                if track.id != library.tracks.last?.id {
                    Divider().overlay(Soda.divider).padding(.leading, 76)
                }
            }
        }
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .environment(\.editMode, $editMode)
    }

    private func row(_ track: LocalTrack, index: Int) -> some View {
        Button {
            guard let song = songs.first(where: { $0.id == "local-\(track.id)" }) else { return }
            if player.isCurrent(song) {
                player.toggle()
            } else {
                player.play(song, queue: songs)
            }
        } label: {
            HStack(spacing: 12) {
                cover(track)

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.soda(14, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    Text(track.artist.isEmpty ? "未知歌手" : track.artist)
                        .font(.soda(11))
                        .foregroundStyle(Soda.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(TimeFmt.mmss(track.duration))
                    .font(.soda(11, .medium))
                    .monospacedDigit()
                    .foregroundStyle(Soda.textTertiary.opacity(0.7))

                Image(systemName: "play.circle")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Soda.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                library.delete(track.id)
                player.show(toast: "已删除《\(track.title)》")
            } label: {
                Label("删除", systemImage: "trash")
            }
            Button {
                if let song = songs.first(where: { $0.id == "local-\(track.id)" }) {
                    player.enqueue(song)
                }
            } label: {
                Label("加入播放队列", systemImage: "arrow.down.to.line")
            }
        }
    }

    private func cover(_ track: LocalTrack) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x3BE87B), Color(hex: 0x1FC9C9)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))

            if let artwork = track.artworkFile {
                let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("LocalMusic/artwork/\(artwork)")
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    // MARK: 导入

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importNote = error.localizedDescription
            player.show(toast: error.localizedDescription)
        case .success(let urls):
            guard !urls.isEmpty else { return }
            isImporting = true
            Task {
                let outcome = await library.importFiles(urls)
                isImporting = false
                var parts: [String] = []
                if outcome.added > 0 { parts.append("导入 \(outcome.added) 首") }
                if outcome.failed > 0 { parts.append("失败 \(outcome.failed) 首") }
                let text = parts.isEmpty ? "没有可导入的音频" : parts.joined(separator: " · ")
                importNote = text
                player.show(toast: text)
            }
        }
    }
}
