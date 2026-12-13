//
//  NativeAccountsScreen.swift
//  Soda · 原生平台账号与歌单（不依赖 MusicFree 插件）
//

import SwiftUI
import UIKit

struct NativeAccountsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = NativeAccountStore.shared
    @ObservedObject private var coordinator = NativeAuthCoordinator.shared

    @State private var showLogin = false
    @State private var playlists: [String: [NativePlaylist]] = [:]
    @State private var loadingID: String?
    @State private var message: String?

    var body: some View {
        ZStack(alignment: .top) {
            Soda.bg.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                    loginCard

                    if store.accounts.isEmpty {
                        emptyState
                    } else {
                        accountList
                    }

                    Color.clear.frame(height: 40)
                }
            }
            .ignoresSafeArea(edges: .top)

            topBar
        }
        .sheet(isPresented: $showLogin) {
            NativeLoginSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(Soda.Radius.sheet)
                .presentationBackground(Soda.bgElevated)
        }
        .onChange(of: store.accounts.count) { _, _ in
            playlists = [:]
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
            Text("原生平台账号")
                .font(.soda(26, .bold))
                .foregroundStyle(Soda.textPrimary)
            Text("直接用网易云 / QQ / 酷狗 / 汽水的扫码登录，凭证存在钥匙串")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 108)
        .padding(.bottom, 16)
    }

    private var loginCard: some View {
        Button { showLogin = true } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Soda.accent.opacity(0.16))
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Soda.accent)
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text("扫码登录平台账号")
                        .font(.soda(13.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("已登录 \(store.accounts.count) 个账号 · 各平台独立保存")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Soda.textTertiary)
            }
            .padding(14)
            .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private var accountList: some View {
        VStack(spacing: 12) {
            ForEach(store.accounts) { account in
                accountCard(account)
            }
        }
        .padding(.horizontal, 20)
    }

    private func accountCard(_ account: NativeAccount) -> some View {
        let tint = Color(hex: account.provider.tint)
        let items = playlists[account.id] ?? []

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(0.18))
                    Image(systemName: account.provider.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(tint)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(account.nickname)
                        .font(.soda(13.5, .semibold))
                        .foregroundStyle(Soda.textPrimary)
                        .lineLimit(1)
                    Text("\(account.provider.name) · \(account.userID)")
                        .font(.soda(10.5))
                        .foregroundStyle(Soda.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if store.currentID == account.id {
                    Text("当前")
                        .font(.soda(10, .bold))
                        .foregroundStyle(Soda.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Soda.accent.opacity(0.12)))
                }
            }

            HStack(spacing: 8) {
                Button {
                    store.select(id: account.id)
                } label: {
                    Text("设为当前")
                        .font(.soda(11, .semibold))
                        .foregroundStyle(Soda.textSecond)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Soda.ink(0.06)))
                }
                .buttonStyle(.plain)
                .disabled(store.currentID == account.id)

                Button {
                    Task { await loadPlaylists(account) }
                } label: {
                    HStack(spacing: 4) {
                        if loadingID == account.id {
                            ProgressView().controlSize(.mini)
                        }
                        Text(items.isEmpty ? "读取歌单" : "\(items.count) 个歌单")
                            .font(.soda(11, .semibold))
                    }
                    .foregroundStyle(Soda.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Soda.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Spacer()

                Button(role: .destructive) {
                    store.remove(id: account.id)
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 13))
                        .foregroundStyle(Soda.like)
                }
                .buttonStyle(.plain)
            }

            if !items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(items.prefix(8)) { playlist in
                        HStack(spacing: 8) {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 12))
                                .foregroundStyle(Soda.textTertiary)
                            Text(playlist.name)
                                .font(.soda(12))
                                .foregroundStyle(Soda.textSecond)
                                .lineLimit(1)
                            Spacer()
                            Text("\(playlist.trackCount)")
                                .font(.soda(10.5))
                                .foregroundStyle(Soda.textTertiary)
                                .monospacedDigit()
                        }
                        .padding(.vertical, 6)
                    }
                }
            }

            if let message, message.hasPrefix(account.id) {
                Text(String(message.dropFirst(account.id.count)))
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.like)
            }
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
    }

    private func loadPlaylists(_ account: NativeAccount) async {
        guard loadingID == nil else { return }
        loadingID = account.id
        message = nil
        defer { loadingID = nil }
        do {
            let items = try await NativeAuthCoordinator.playlists(for: account)
            playlists[account.id] = items
        } catch {
            message = account.id + (error.localizedDescription)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.2.slash")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(Soda.textTertiary.opacity(0.6))
            Text("还没有原生平台账号")
                .font(.soda(14, .medium))
                .foregroundStyle(Soda.textSecond)
            Text("扫码登录后会在这里列出账号与歌单")
                .font(.soda(11.5))
                .foregroundStyle(Soda.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
    }
}

// MARK: - 登录面板

struct NativeLoginSheet: View {
    @ObservedObject private var coordinator = NativeAuthCoordinator.shared
    @ObservedObject private var qishui = QishuiNative.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Soda.bgElevated.ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Text("扫码登录")
                        .font(.soda(20, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Spacer()
                    Button("关闭") { coordinator.cancel(); dismiss() }
                        .font(.soda(12.5, .semibold))
                        .foregroundStyle(Soda.textSecond)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(NativeProvider.allCases) { provider in
                            Button {
                                Task { await coordinator.start(provider) }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: provider.symbol)
                                    Text(provider.name)
                                }
                                .font(.soda(11.5, .semibold))
                                .foregroundStyle(coordinator.provider == provider ? .black : Soda.textSecond)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(coordinator.provider == provider
                                                   ? Soda.accent : Soda.ink(0.06))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(.white)
                        .frame(width: 210, height: 210)
                    if let data = coordinator.qrImageData, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.none)
                            .frame(width: 182, height: 182)
                    } else {
                        ProgressView().tint(Soda.accent)
                    }
                }

                Text(coordinator.status.isEmpty ? "选择一个平台获取二维码" : coordinator.status)
                    .font(.soda(12))
                    .foregroundStyle(Soda.textSecond)
                    .multilineTextAlignment(.center)

                if let error = coordinator.errorMessage {
                    Text(error)
                        .font(.soda(11.5))
                        .foregroundStyle(Soda.like)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }

                if coordinator.qrImageData != nil {
                    Button("重新获取") {
                        Task { await coordinator.start(coordinator.provider) }
                    }
                    .font(.soda(12.5, .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Soda.accent))
                }

                Spacer(minLength: 20)
            }
        }
        .sheet(isPresented: Binding(
            get: { qishui.verificationWebView != nil },
            set: { if !$0 { qishui.cancelVerification() } }
        )) {
            if let web = qishui.verificationWebView {
                QishuiVerificationView(webView: web) { qishui.cancelVerification() }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
        }
        .onDisappear { coordinator.cancel() }
    }
}
