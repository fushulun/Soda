//
//  LyricOffsetSheet.swift
//  歌词校准：粗调 / 细调 / 重置
//

import SwiftUI
import UniformTypeIdentifiers

struct LyricOffsetSheet: View {
    let song: Song

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var store = LyricOffsetStore.shared
    @ObservedObject private var alignStore = LyricAlignStore.shared
    @ObservedObject private var assets = LXAssetStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var isAligning = false
    @State private var alignNote: String?
    @State private var showLyricPicker = false
    @State private var lyricNote: String?

    private var offset: Double { store.offset(for: song.id) }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 18) {
                valueDisplay

                HStack(spacing: 10) {
                    stepButton("-0.5") { apply(-0.5) }
                    stepButton("-0.1") { apply(-0.1) }
                    stepButton("+0.1") { apply(0.1) }
                    stepButton("+0.5") { apply(0.5) }
                }

                lyricSection
                alignSection

                Button {
                    store.reset(song.id)
                    player.show(toast: "歌词校准已重置")
                } label: {
                    Text("重置为 0")
                        .font(.soda(12.5, .semibold))
                        .foregroundStyle(store.hasOffset(song.id) ? Soda.like : Soda.textTertiary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Soda.ink(0.06)))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(!store.hasOffset(song.id))

                Text("正数 = 歌词提前（歌词跑得慢就加），负数 = 歌词延后。\n每首歌单独记住，最多 ±3 秒。")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 28)
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
    }

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("歌词校准")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text(song.title)
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                        .lineLimit(1)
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

    private var valueDisplay: some View {
        VStack(spacing: 4) {
            Text(String(format: "%+.1f", offset))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(abs(offset) < 0.05 ? Soda.textSecond : Soda.accent)
                .monospacedDigit()
                .contentTransition(.numericText())
            Text("秒")
                .font(.soda(11))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var lyricSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    showLyricPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.badge.plus").font(.system(size: 12, weight: .bold))
                        Text("导入 .lrc").font(.soda(12.5, .bold))
                    }
                    .foregroundStyle(Soda.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Soda.ink(0.07)))
                }
                .buttonStyle(BounceButtonStyle())

                if LXAssetStore.shared.isManual(song.id) {
                    Button {
                        player.clearManualLyric(songID: song.id)
                        lyricNote = nil
                        player.show(toast: "已移除导入的歌词")
                    } label: {
                        Text("移除")
                            .font(.soda(12.5, .semibold))
                            .foregroundStyle(Soda.like)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Soda.ink(0.06)))
                    }
                    .buttonStyle(BounceButtonStyle())
                }
            }

            if let lyricNote {
                Text(lyricNote)
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.accent.opacity(0.9))
                    .multilineTextAlignment(.center)
            } else if LXAssetStore.shared.isManual(song.id) {
                Text("当前用的是手动导入的歌词（插件不会再覆盖）")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .fileImporter(isPresented: $showLyricPicker,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { result in
            handleLyricImport(result)
        }
    }

    private func handleLyricImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            lyricNote = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            guard let data = try? Data(contentsOf: url),
                  let text = Self.decodeLyricData(data) else {
                lyricNote = "这个文件读不出来（试试 UTF-8 或 GB18030 编码）"
                return
            }
            let count = player.applyManualLyric(text, songID: song.id)
            if count > 0 {
                lyricNote = "已载入 \(count) 句歌词"
                player.show(toast: "歌词已更新")
            } else {
                lyricNote = "没解析出时间轴，确认是 .lrc 格式"
            }
        }
    }

    /// .lrc 常见两种编码：UTF-8 和 GB18030
    private static func decodeLyricData(_ data: Data) -> String? {
        var text: String?
        if let utf8 = String(data: data, encoding: .utf8) {
            text = utf8
        } else {
            let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
            text = String(data: data, encoding: gb)
        }
        guard var result = text else { return nil }
        if result.hasPrefix("\u{FEFF}") { result.removeFirst() }
        return result
    }

    @ViewBuilder
    private var alignSection: some View {
        VStack(spacing: 9) {
            Button {
                autoAlign()
            } label: {
                HStack(spacing: 7) {
                    if isAligning {
                        ProgressView().tint(.black).scaleEffect(0.68)
                    } else {
                        Image(systemName: "waveform.badge.magnifyingglass")
                            .font(.system(size: 12, weight: .bold))
                    }
                    Text(isAligning ? "正在分析音频…" : "自动按行对齐")
                        .font(.soda(13, .bold))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
            .disabled(isAligning || song.lyrics.isEmpty)

            if let alignNote {
                Text(alignNote)
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
                    .multilineTextAlignment(.center)
            } else if alignStore.hasAlignment(song.id) {
                Text(alignStore.summaryText(for: song.id) ?? "")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.accent.opacity(0.9))
            }

            if alignStore.hasAlignment(song.id) {
                Button {
                    alignStore.clear(song.id)
                    alignNote = nil
                    player.show(toast: "已清除逐行对齐")
                } label: {
                    Text("清除逐行对齐")
                        .font(.soda(11, .medium))
                        .foregroundStyle(Soda.like.opacity(0.9))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stepButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Soda.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Soda.ink(0.07)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Soda.ink(0.06), lineWidth: 0.6)
                )
        }
        .buttonStyle(BounceButtonStyle())
    }

    private func autoAlign() {
        guard !song.lyrics.isEmpty else { return }
        isAligning = true
        alignNote = nil
        let lineTimes = song.lyrics.map { $0.time }

        Task {
            do {
                let url = try await audioFile()
                let outcome = try await Task.detached(priority: .userInitiated) { [lineTimes] in
                    try LyricAligner.align(audioURL: url, lineTimes: lineTimes)
                }.value

                alignStore.save(song.id, times: outcome.times)
                alignNote = String(format: "已调整 %d/%d 句 · 平均 %.2fs · 起音点 %d 个",
                                   outcome.moved, lineTimes.count, outcome.averageShift, outcome.onsetCount)
                player.show(toast: "已按行对齐")
            } catch {
                alignNote = error.localizedDescription
            }
            isAligning = false
        }
    }

    /// 优先用已下载的文件；没有就临时下一份到 tmp
    private func audioFile() async throws -> URL {
        if let local = DownloadManager.shared.localURL(for: song.id) { return local }

        guard let remote = song.audioURL else { throw AlignSourceError.noSource }

        let (temp, _) = try await URLSession.shared.download(from: remote)
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("align-\(UUID().uuidString).audio")
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.copyItem(at: temp, to: dest)
        return dest
    }

    private enum AlignSourceError: LocalizedError {
        case noSource
        var errorDescription: String? { "这首歌还没有可用的音频地址，先播放或下载一次" }
    }

    private func apply(_ delta: Double) {
        let value = store.adjust(song.id, by: delta)
        player.show(toast: value == 0 ? "歌词已对齐" : String(format: "歌词偏移 %+.1fs", value))
    }
}
