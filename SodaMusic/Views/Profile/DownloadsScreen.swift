//
//  DownloadsScreen.swift
//  下载管理：进度 / 已下载大小 / 删除 / 本地播放
//

import SwiftUI

struct DownloadsScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var downloads = DownloadManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var confirmClear = false

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    summary

                    if downloads.items.isEmpty {
                        emptyState
                    } else {
                        VStack(spacing: 0) {
                            ForEach(downloads.items) { item in
                                row(item)
                                Divider()
                                    .overlay(Soda.divider)
                                    .padding(.leading, 68)
                            }
                        }
                        .padding(.top, 4)

                        Text("下载的文件存在 App 沙盒 Documents/SodaDownloads 里\n播放时会自动优先用本地文件")
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.ink(0.22))
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .padding(.top, 22)
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .safeAreaInset(edge: .bottom) {
            if player.currentSong != nil {
                MiniPlayerBar()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4)
            }
        }
        .alert("清空所有下载？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                downloads.clearAll()
                player.show(toast: "已清空下载")
            }
        } message: {
            Text("本地文件会被一起删掉，不可恢复。")
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            GlassCircleButton(icon: "chevron.left", size: 36) { dismiss() }
            Spacer()
            GlassCircleButton(icon: "trash", size: 36) {
                confirmClear = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: 概览

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("下载管理")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text(summaryText)
                .font(.soda(11.5, .medium))
                .foregroundStyle(Soda.ink(0.35))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 14)
    }

    private var summaryText: String {
        var parts = ["已下载 \(downloads.finishedItems.count) 首",
                     "共 \(ByteFmt.text(downloads.totalBytes))"]
        if !downloads.runningItems.isEmpty { parts.append("\(downloads.runningItems.count) 个进行中") }
        if !downloads.queuedItems.isEmpty { parts.append("\(downloads.queuedItems.count) 个排队") }
        if !downloads.pausedItems.isEmpty { parts.append("\(downloads.pausedItems.count) 个暂停") }
        return parts.joined(separator: " · ")
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Soda.ink(0.2))
            Text("还没有下载任何歌曲")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.ink(0.45))
            Text("在播放页点「下载」，或在 Song.audioURL 里填一个音频地址")
                .font(.soda(11.5))
                .foregroundStyle(Soda.ink(0.28))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 50)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    // MARK: 行

    private func row(_ item: DownloadItem) -> some View {
        let song = MockData.songs.first(where: { $0.id == item.id })

        return HStack(spacing: 12) {
            ZStack {
                if let song {
                    CoverArt(song: song, size: 48, corner: 12, showSymbol: true)
                } else {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Soda.surfaceHi)
                        .frame(width: 48, height: 48)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.soda(14.5, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.artist)
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.ink(0.4))

                    Text("·")
                        .foregroundStyle(Soda.ink(0.2))

                    Text(stateText(item))
                        .font(.soda(11, .medium))
                        .foregroundStyle(stateColor(item))
                }

                if item.state == .running || item.state == .paused {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Soda.ink(0.10)).frame(height: 3)
                            Capsule().fill(item.state == .running ? Soda.accent : Soda.star)
                                .frame(width: max(2, g.size.width * item.progress), height: 3)
                        }
                    }
                    .frame(height: 3)
                    .padding(.top, 2)
                } else if item.state == .failed, let failure = item.failure {
                    Text(failure)
                        .font(.soda(10))
                        .foregroundStyle(Soda.like.opacity(0.8))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if item.state == .running || item.state == .queued {
                Button {
                    downloads.pause(item.id)
                } label: {
                    Image(systemName: "pause.circle")
                        .font(.system(size: 24))
                        .foregroundStyle(item.state == .queued ? Soda.textSecond : Soda.accent)
                }
                .buttonStyle(BounceButtonStyle())
            } else if item.state == .paused, let song {
                Button {
                    _ = downloads.resume(song)
                } label: {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Soda.star)
                }
                .buttonStyle(BounceButtonStyle())
            }

            if item.state == .finished, song != nil {
                Button {
                    if let song { play(song, item: item) }
                } label: {
                    Image(systemName: player.currentSong?.id == item.id && player.isPlaying
                          ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Soda.ink(0.85))
                }
                .buttonStyle(BounceButtonStyle())
            }

            Button {
                downloads.remove(item.id)
                player.show(toast: "已删除《\(item.title)》")
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Soda.ink(0.28))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture {
            guard item.state == .finished, let song else { return }
            play(song, item: item)
        }
    }

    private func play(_ song: Song, item: DownloadItem) {
        if player.currentSong?.id == item.id {
            player.toggle()
        } else {
            player.play(song, queue: MockData.songs)
        }
    }

    private func stateText(_ item: DownloadItem) -> String {
        switch item.state {
        case .queued:
            if let position = downloads.queuePosition(of: item.id) {
                return "排队中 · 第 \(position) 位"
            }
            return "排队中"
        case .running:  return "下载中 \(Int(item.progress * 100))%"
        case .paused:   return "已暂停 \(Int(item.progress * 100))%（可续传）"
        case .finished: return ByteFmt.text(item.bytes)
        case .failed:   return "失败"
        }
    }

    private func stateColor(_ item: DownloadItem) -> Color {
        switch item.state {
        case .queued:   return Soda.textSecond
        case .running:  return Soda.accent
        case .paused:   return Soda.star
        case .finished: return Soda.textSecond
        case .failed:   return Soda.like
        }
    }
}
