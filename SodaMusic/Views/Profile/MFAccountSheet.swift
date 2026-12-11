//
//  MFAccountSheet.swift
//  MusicFree 插件账号：扫码登录 / Cookie 登录 / 退出
//

import SwiftUI
import CoreImage.CIFilterBuiltins

struct MFAccountSheet: View {
    let plugin: MFPlugin

    @EnvironmentObject private var player: AudioPlayerManager
    @ObservedObject private var engine = MusicFreeEngine.shared
    @ObservedObject private var store = MFAccountStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var variables: [MFUserVariable] = []
    @State private var methods: [MFLoginMethod] = []
    @State private var values: [String: String] = [:]

    @State private var qrImage: UIImage?
    @State private var qrHint: String?
    @State private var remaining: Int = 0
    @State private var isFetchingQR = false
    @State private var statusLine: String?
    @State private var pollTask: Task<Void, Never>?
    @State private var session: String?

    private var account: MFAccount? { store.account(for: plugin.id) }
    private var loggedIn: Bool { store.isLoggedIn(plugin.id) }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if loggedIn {
                        profileCard
                    } else if !methods.isEmpty {
                        qrSection
                    }

                    if !variables.isEmpty {
                        cookieSection
                    }

                    if !loggedIn && methods.isEmpty && variables.isEmpty {
                        Text("这个插件没有声明登录方式，直接用就行。")
                            .font(.soda(11.5))
                            .foregroundStyle(Soda.textTertiary)
                    }

                    note
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 26)
            }
        }
        .background(Soda.bgElevated.ignoresSafeArea())
        .onAppear(perform: load)
        .onDisappear { pollTask?.cancel() }
    }

    // MARK: 头部

    private var header: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("账号")
                        .font(.soda(16, .bold))
                        .foregroundStyle(Soda.textPrimary)
                    Text("\(plugin.name) · \(plugin.platform)")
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

    // MARK: 已登录

    private var profileCard: some View {
        HStack(spacing: 12) {
            avatarView

            VStack(alignment: .leading, spacing: 3) {
                Text(account?.nickname ?? "已登录")
                    .font(.soda(15, .bold))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(1)
                Text(account?.loggedInAt.map { "登录于 " + TimeFmt.relative($0) } ?? "会话已保存")
                    .font(.soda(10.5))
                    .foregroundStyle(Soda.textTertiary)
            }

            Spacer()

            Button {
                store.logout(plugin.id)
                engine.invalidateRuntime(plugin.id)
                player.show(toast: "已退出 \(plugin.name)")
                load()
            } label: {
                Text("退出")
                    .font(.soda(12, .semibold))
                    .foregroundStyle(Soda.like)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Soda.ink(0.06)))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
    }

    @ViewBuilder
    private var avatarView: some View {
        if let raw = account?.avatar, let url = URL(string: raw) {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    fallbackAvatar
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(Circle())
        } else {
            fallbackAvatar
        }
    }

    private var fallbackAvatar: some View {
        Circle()
            .fill(LinearGradient(colors: [Soda.accent, Soda.accent.opacity(0.55)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 44, height: 44)
            .overlay(
                Image(systemName: "person.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.7))
            )
    }

    // MARK: 扫码

    private var qrSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("扫码登录")
                .font(.soda(13, .bold))
                .foregroundStyle(Soda.textPrimary)

            if let qrImage {
                VStack(spacing: 10) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 190, height: 190)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let qrHint {
                        Text(qrHint)
                            .font(.soda(11))
                            .foregroundStyle(Soda.textSecond)
                            .multilineTextAlignment(.center)
                    }

                    if remaining > 0 {
                        Text("\(remaining)s 后失效")
                            .font(.soda(10.5))
                            .foregroundStyle(Soda.textTertiary)
                            .monospacedDigit()
                    }

                    if let statusLine {
                        Text(statusLine)
                            .font(.soda(11, .semibold))
                            .foregroundStyle(Soda.accent)
                    }

                    Button {
                        Task { await fetchQR() }
                    } label: {
                        Text("换一张")
                            .font(.soda(11.5, .semibold))
                            .foregroundStyle(Soda.textSecond)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Soda.ink(0.06)))
                    }
                    .buttonStyle(BounceButtonStyle())
                }
                .frame(maxWidth: .infinity)
            } else {
                Button {
                    Task { await fetchQR() }
                } label: {
                    HStack(spacing: 7) {
                        if isFetchingQR {
                            ProgressView().tint(.black).scaleEffect(0.68)
                        } else {
                            Image(systemName: "qrcode").font(.system(size: 12, weight: .bold))
                        }
                        Text(isFetchingQR ? "正在获取二维码…" : (methods.first?.name ?? "获取登录二维码"))
                            .font(.soda(13, .bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Soda.accent))
                }
                .buttonStyle(BounceButtonStyle())
                .disabled(isFetchingQR)
            }
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
    }

    // MARK: Cookie

    private var cookieSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cookie / 变量")
                .font(.soda(13, .bold))
                .foregroundStyle(Soda.textPrimary)

            ForEach(variables) { variable in
                VStack(alignment: .leading, spacing: 5) {
                    Text(variable.name)
                        .font(.soda(11, .semibold))
                        .foregroundStyle(Soda.textSecond)

                    TextField(variable.key, text: Binding(
                        get: { values[variable.key] ?? "" },
                        set: { values[variable.key] = $0 }
                    ), axis: .vertical)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Soda.textPrimary)
                    .lineLimit(2...4)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(Soda.ink(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    if !variable.hint.isEmpty {
                        Text(variable.hint)
                            .font(.soda(9.5))
                            .foregroundStyle(Soda.textTertiary)
                            .lineSpacing(2)
                    }
                }
            }

            Button {
                store.saveVariables(values.filter { !$0.value.isEmpty },
                                    pluginID: plugin.id,
                                    platform: plugin.platform)
                engine.invalidateRuntime(plugin.id)
                player.show(toast: "已保存，下次解析生效")
            } label: {
                Text("保存")
                    .font(.soda(12.5, .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Soda.accent))
            }
            .buttonStyle(BounceButtonStyle())
        }
        .padding(14)
        .background(Soda.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Soda.ink(0.07), lineWidth: 0.7)
        )
    }

    private var note: some View {
        Text("登录后插件能拿到更高码率和自己的歌单；Cookie 存在本机 UserDefaults，不会上传。\n部分插件不登录也能解析（走第三方备源），登录只是锦上添花。")
            .font(.soda(10.5))
            .foregroundStyle(Soda.textTertiary)
            .lineSpacing(3)
    }

    // MARK: 逻辑

    private func load() {
        variables = engine.userVariables(pluginID: plugin.id)
        methods = engine.loginMethods(pluginID: plugin.id)
        values = store.variables(for: plugin.id)

        if loggedIn, account?.nickname == nil {
            Task {
                if let info = await engine.accountInfo(pluginID: plugin.id) {
                    store.updateProfile(info, pluginID: plugin.id)
                }
            }
        }
    }

    private func fetchQR() async {
        isFetchingQR = true
        statusLine = nil
        do {
            let result = try await engine.loginSession(pluginID: plugin.id)
            session = result.session
            qrHint = result.hint
            remaining = Int(result.expiresIn)
            qrImage = QRCode.image(from: result.qrText ?? result.session)
            startPolling(session: result.session, expiresIn: result.expiresIn)
        } catch {
            statusLine = nil
            qrHint = error.localizedDescription
            player.show(toast: error.localizedDescription)
        }
        isFetchingQR = false
    }

    private func startPolling(session: String, expiresIn: Double) {
        pollTask?.cancel()
        pollTask = Task {
            var left = Int(expiresIn)
            while left > 0 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }
                left -= 2
                await MainActor.run { remaining = max(0, left) }

                guard let result = try? await engine.pollLogin(plugin.id, session: session) else { continue }

                switch result.status {
                case "success", "ok", "logged_in":
                    await MainActor.run {
                        store.saveSession(result.session ?? session,
                                          pluginID: plugin.id,
                                          platform: plugin.platform,
                                          info: result.info)
                        engine.invalidateRuntime(plugin.id)
                        player.show(toast: "已登录 \(plugin.name)")
                        resetQR()
                        load()
                    }
                    return
                case "fail", "failed", "expired":
                    await MainActor.run {
                        statusLine = "二维码已失效，换一张"
                        resetQR(keepStatus: true)
                    }
                    return
                default:
                    await MainActor.run { statusLine = "等待扫码确认…" }
                }
            }

            await MainActor.run { resetQR() }
        }
    }

    private func resetQR(keepStatus: Bool = false) {
        pollTask?.cancel()
        pollTask = nil
        qrImage = nil
        session = nil
        remaining = 0
        if !keepStatus { statusLine = nil }
    }
}

// MARK: - 二维码

enum QRCode {
    static func image(from text: String, size: CGFloat = 240) -> UIImage? {
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"

        guard let output = filter.outputImage else { return nil }
        let scale = size / output.extent.width
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
