//
//  StorageScreen.swift
//  存储空间管理：占用总览 + 分项清理
//

import SwiftUI

struct StorageScreen: View {
    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var storage = StorageManager.shared
    @Environment(\.dismiss) private var dismiss

    @State private var pendingClear: StorageItem?

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    summaryCard
                    list
                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .task { storage.refresh() }
        .alert(item: $pendingClear) { item in
            Alert(title: Text("清理\(item.title)？"),
                  message: Text("会删除 \(ByteFmt.text(item.bytes)) 数据，不可恢复。"),
                  primaryButton: .destructive(Text("清理")) {
                      item.clear?()
                      storage.refresh()
                      player.show(toast: "已清理\(item.title)")
                  },
                  secondaryButton: .cancel(Text("取消")))
        }
    }

    // MARK: 顶栏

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
            Text("存储空间")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("下载、插件、音源、缓存占了多少，一眼看完")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    // MARK: 总览

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ByteFmt.text(storage.totalBytes))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(Soda.textPrimary)
                Text("占用")
                    .font(.soda(12))
                    .foregroundStyle(Soda.textTertiary)
                Spacer()
                if storage.refreshing {
                    ProgressView().tint(Soda.accent).scaleEffect(0.7)
                }
            }

            // 分段条
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(storage.items) { item in
                        let width = max(0, geo.size.width * storage.share(item))
                        if width > 0.6 {
                            Rectangle()
                                .fill(Color(hex: item.hex))
                                .frame(width: width)
                        }
                    }
                    if storage.totalBytes == 0 {
                        Rectangle().fill(Soda.ink(0.08))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)

            Text("条形按占比排列：绿=下载 · 紫=插件 · 蓝=音源 · 黄=歌词 · 橙=直链")
                .font(.soda(9.5))
                .foregroundStyle(Soda.textTertiary.opacity(0.8))
        }
        .padding(16)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    // MARK: 列表

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(storage.items) { item in
                row(item)
                if item.id != storage.items.last?.id {
                    Divider().overlay(Soda.divider).padding(.leading, 66)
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

    @ViewBuilder
    private func row(_ item: StorageItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(hex: item.hex))
                .frame(width: 30, height: 30)
                .background(Color(hex: item.hex).opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.soda(13, .semibold))
                    .foregroundStyle(Soda.textPrimary)
                Text(item.detail)
                    .font(.soda(10))
                    .foregroundStyle(Soda.textTertiary)
            }

            Spacer(minLength: 6)

            Text(ByteFmt.text(item.bytes))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(item.bytes > 0 ? Soda.textSecond : Soda.textTertiary.opacity(0.6))

            if let clear = item.clear {
                Button {
                    pendingClear = item
                } label: {
                    Text("清理")
                        .font(.soda(11.5, .semibold))
                        .foregroundStyle(item.bytes > 0 ? Soda.like : Soda.textTertiary.opacity(0.6))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Soda.ink(0.05)))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(item.bytes == 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
