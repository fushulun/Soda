//
//  LinkInfoSheet.swift
//  直链缓存详情：看这条链什么时候存的、手动重解析 / 复制 / 删除
//

import SwiftUI
import UIKit

struct LinkInfoSheet: View {
    let song: Song

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var cache = LinkCache.shared
    @Environment(\.dismiss) private var dismiss

    @State private var isRefreshing = false
    @State private var errorText: String?

    private var link: CachedLink? { cache.link(for: song.id) }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if link == nil {
                        emptyState
                    } else {
                        infoCard
                        actions
                    }
                    note
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
        .alert("出了点问题", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("直链缓存")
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

    // MARK: 内容

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "link.badge.plus")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Soda.textTertiary)
            Text("这首歌还没有缓存直链")
                .font(.soda(12.5, .medium))
                .foregroundStyle(Soda.textSecond)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Soda.accent)
                Text("缓存于 \(cache.savedText(for: song.id))")
                    .font(.soda(11, .semibold))
                    .foregroundStyle(Soda.accent)
                Spacer()
                Text(hostText)
                    .font(.soda(10))
                    .foregroundStyle(Soda.textTertiary)
            }

            Text(link?.url ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Soda.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Soda.ink(0.06), lineWidth: 0.7)
        )
    }

    private var hostText: String {
        guard let raw = link?.url, let url = URL(string: raw), let host = url.host else { return "" }
        return host
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    refresh()
                } label: {
                    HStack(spacing: 6) {
                        if isRefreshing {
                            ProgressView().tint(.black).scaleEffect(0.65)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .bold))
                        }
                        Text(isRefreshing ? "解析中…" : "重新解析")
                            .font(.soda(13, .bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.accent))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(isRefreshing)

                Button {
                    UIPasteboard.general.string = link?.url
                    player.show(toast: "已复制直链")
                } label: {
                    Text("复制")
                        .font(.soda(13, .medium))
                        .foregroundStyle(Soda.textSecond)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Soda.ink(0.06)))
                }
                .buttonStyle(BounceButtonStyle())
            }

            Button {
                cache.remove(song.id)
                player.show(toast: "已删除这首歌的直链缓存")
                dismiss()
            } label: {
                Text("删除缓存（下次播放会重新解析）")
                    .font(.soda(11.5, .medium))
                    .foregroundStyle(Soda.like.opacity(0.9))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
        }
    }

    private var note: some View {
        Text("平台直链带 token，通常几小时到几天就失效。播放失败时 App 会自动清掉缓存并重新解析一次；也可以在这里手动重解析。")
            .font(.soda(10.5))
            .foregroundStyle(Soda.textTertiary)
            .lineSpacing(3)
            .padding(.top, 2)
    }

    // MARK: 动作

    private func refresh() {
        isRefreshing = true
        Task {
            do {
                let url = try await player.refreshLink(for: song)
                player.show(toast: "已更新直链 · \(url.host ?? "")")
            } catch {
                errorText = error.localizedDescription
            }
            isRefreshing = false
        }
    }
}
