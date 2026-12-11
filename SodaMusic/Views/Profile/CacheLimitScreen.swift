//
//  CacheLimitScreen.swift
//  缓存上限：直链 / 歌词封面 / 下载音频
//

import SwiftUI

struct CacheLimitScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var policy = CachePolicy.shared
    @ObservedObject private var links = LinkCache.shared
    @ObservedObject private var assets = LXAssetStore.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @Environment(\.dismiss) private var dismiss

    private let linkOptions = [100, 300, 500, 1000, 0]
    private let assetOptions = [200, 500, 1000, 2000, 0]
    private let downloadOptions = [500, 1024, 2048, 5120, 0]

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header

                    group(title: "直链缓存",
                          current: "现在 \(links.count) 条",
                          options: linkOptions.map { ($0, $0 == 0 ? "不限" : "\($0) 条") },
                          selected: policy.linkLimit) { policy.setLinkLimit($0) }

                    group(title: "歌词 / 封面缓存",
                          current: "现在 \(assets.assets.count) 首",
                          options: assetOptions.map { ($0, $0 == 0 ? "不限" : "\($0) 首") },
                          selected: policy.assetLimit) { policy.setAssetLimit($0) }

                    group(title: "下载音频",
                          current: "现在 \(ByteFmt.text(downloads.totalBytes))",
                          options: downloadOptions.map {
                              ($0, $0 == 0 ? "不限" : ($0 >= 1024
                                   ? String(format: "%.0f GB", Double($0) / 1024)
                                   : "\($0) MB"))
                          },
                          selected: policy.downloadLimitMB) { policy.setDownloadLimit($0) }

                    footer

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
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
            Text("缓存上限")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("超过上限会自动按「最久没用」淘汰，不用手动清")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private func group(title: String,
                       current: String,
                       options: [(Int, String)],
                       selected: Int,
                       action: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.soda(13, .bold))
                    .foregroundStyle(Soda.textPrimary)
                Spacer()
                Text(current)
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
            }

            FlowChips(items: options, selected: selected) { value in
                action(value)
                player.show(toast: "\(title) 上限：\(options.first(where: { $0.0 == value })?.1 ?? "")")
            }
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note = policy.lastEnforced {
                Text("上次自动清理：\(note)")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.accent.opacity(0.9))
            }

            Text("淘汰规则：直链按保存时间、歌词按抓取时间、下载按完成时间，旧的先走。\n手动导入的 .lrc 不会被清理。\n正在播放 / 已暂停（有续传数据）的下载不会被删。")
                .font(.soda(10.5))
                .foregroundStyle(Soda.textTertiary)
                .lineSpacing(3)

            Button {
                let outcome = policy.enforceAll()
                let total = outcome.links + outcome.assets
                if total == 0 && outcome.bytes == 0 {
                    player.show(toast: "都在上限内，不需要清理")
                } else {
                    player.show(toast: "已清理 \(total) 条 · \(ByteFmt.text(outcome.bytes))")
                }
            } label: {
                Text("立即按上限清理")
                    .font(.soda(12.5, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.ink(0.06)))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - 选项 chips

private struct FlowChips: View {
    let items: [(Int, String)]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { value, label in
                Button {
                    onSelect(value)
                } label: {
                    Text(label)
                        .font(.soda(12, .semibold))
                        .foregroundStyle(selected == value ? .black : Soda.textSecond)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(selected == value ? Soda.accent : Soda.ink(0.06)))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }
}
