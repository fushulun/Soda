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
                        .frame(width: 250, height: 250)
                        .padding(10)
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

                    HStack(spacing: 8) {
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

                        Button {
                            Task { await autoLogin() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
                                Text("自动登录").font(.soda(11.5, .bold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Soda.accent))
                        }
                        .buttonStyle(BounceButtonStyle())
                    }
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
                Task { await autoLogin(saved: true) }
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
            qrImage = await QRCode.image(from: result.qrText ?? result.session)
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
            var rounds = 0

            while left > 0 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if Task.isCancelled { return }
                left -= 2
                rounds += 1
                await MainActor.run { remaining = max(0, left) }

                guard let result = try? await engine.pollLogin(plugin.id, session: session) else {
                    continue
                }

                // 插件换了 session 或给了账号信息，都算"扫码那边有进展"
                let newSession = result.session
                let finished = result.status == "success" || result.info != nil
                    || (newSession != nil && newSession != session)

                if finished {
                    let finalSession = newSession ?? session
                    let cookieKey = engine.sessionCookieKey(pluginID: plugin.id)
                    await MainActor.run {
                        store.saveSession(finalSession,
                                          pluginID: plugin.id,
                                          platform: plugin.platform,
                                          info: result.info)
                        if let cookieKey {
                            store.mergeVariable(cookieKey, value: finalSession,
                                                pluginID: plugin.id, platform: plugin.platform)
                        }
                        engine.invalidateRuntime(plugin.id)
                    }

                    // 有些插件 poll 只给 session，不给账号信息：再探一次才算数
                    if await engine.probeAccount(pluginID: plugin.id) != nil || result.info != nil {
                        await MainActor.run {
                            if let info = result.info {
                                store.updateProfile(info, pluginID: plugin.id)
                            }
                            store.clearExpired(plugin.id)
                            pollTask = nil
                            resetQR()
                            load()
                            player.show(toast: "已登录 \(plugin.name)")
                        }
                        return
                    }
                }

                if result.status == "failed" {
                    await MainActor.run {
                        statusLine = "二维码已失效，换一张"
                        resetQR(keepStatus: true)
                    }
                    return
                }

                // 每 3 轮（约 6 秒）兜底探一次：有些插件 poll 永远返回 pending
                if rounds % 3 == 0, let info = await engine.probeAccount(pluginID: plugin.id) {
                    let finalSession = newSession ?? session
                    let cookieKey = engine.sessionCookieKey(pluginID: plugin.id)
                    await MainActor.run {
                        store.saveSession(finalSession,
                                          pluginID: plugin.id,
                                          platform: plugin.platform,
                                          info: info)
                        if let cookieKey {
                            store.mergeVariable(cookieKey, value: finalSession,
                                                pluginID: plugin.id, platform: plugin.platform)
                        }
                        engine.invalidateRuntime(plugin.id)
                        store.clearExpired(plugin.id)
                        pollTask = nil
                        resetQR()
                        load()
                        player.show(toast: "已登录 \(plugin.name)")
                    }
                    return
                }

                await MainActor.run {
                    statusLine = result.status == "waiting"
                        ? "等待扫码确认…"
                        : "等待扫码确认… (\(result.status))"
                }
            }

            await MainActor.run { resetQR() }
        }
    }

    /// 不扫码的登录方式：用已保存的会话 / Cookie 直接验一次
    @MainActor
    private func autoLogin(saved: Bool = false) async {
        // 先把输入框里没保存的内容一起带上，免得用户填完忘点保存
        let live = values.filter { !$0.value.isEmpty }
        if !live.isEmpty {
            store.saveVariables(live, pluginID: plugin.id, platform: plugin.platform)
            engine.invalidateRuntime(plugin.id)
        }

        statusLine = saved ? "已保存，正在验证…" : "正在用已保存的会话验证…"

        // 先把扫码拿到的 session 存下来，再探
        if let session, !store.isLoggedIn(plugin.id) {
            store.saveSession(session, pluginID: plugin.id, platform: plugin.platform, info: nil)
            if let key = engine.sessionCookieKey(pluginID: plugin.id) {
                store.mergeVariable(key, value: session, pluginID: plugin.id, platform: plugin.platform)
            }
            engine.invalidateRuntime(plugin.id)
        }

        if await engine.probeAccount(pluginID: plugin.id) != nil {
            store.clearExpired(plugin.id)
            if let info = await engine.accountInfo(pluginID: plugin.id) {
                store.updateProfile(info, pluginID: plugin.id)
            }
            pollTask?.cancel()
            resetQR()
            load()
            player.show(toast: "已自动登录 \(plugin.name)")
        } else {
            store.registerVerificationFailure(plugin.id)
            statusLine = live.isEmpty
                ? "没有可用的会话：粘贴 Cookie 后再点自动登录"
                : "验证失败：Cookie 可能过期了"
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

    /// 插件给的可能是：二维码文本 / data:image base64 / 图片 URL
    static func image(from raw: String, size: CGFloat = 300) async -> UIImage? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        // 插件直接给图片
        if text.hasPrefix("data:image") {
            if let comma = text.firstIndex(of: ","),
               let data = Data(base64Encoded: String(text[text.index(after: comma)...])),
               let image = UIImage(data: data) {
                return image
            }
        }
        if text.lowercased().hasPrefix("http"),
           text.lowercased().hasSuffix(".png") || text.lowercased().hasSuffix(".jpg") || text.lowercased().hasSuffix(".jpeg") {
            if let url = URL(string: text),
               let (data, _) = try? await URLSession.shared.data(from: url),
               let image = UIImage(data: data) {
                return image
            }
        }

        return make(text: text, size: size)
    }

    /// 生成二维码。
    /// 关键点：CIFilter 出来的图**没有静区（quiet zone）**，直接贴出来很多扫码器都会失败，
    /// 所以这里手动留 4 个模块的白边，并按整数倍最近邻放大（插值会把边缘糊掉）。
    static func make(text: String, size: CGFloat) -> UIImage? {
        guard !text.isEmpty else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"

        guard let output = filter.outputImage else { return nil }
        let moduleCount = output.extent.width

        let quiet: CGFloat = 4
        let totalModules = moduleCount + quiet * 2
        let scale = max(1, (size / totalModules).rounded(.down))
        let canvas = totalModules * scale

        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let core = context.createCGImage(output, from: output.extent) else { return nil }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: CGSize(width: canvas, height: canvas), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: canvas, height: canvas))

            ctx.cgContext.interpolationQuality = .none
            ctx.cgContext.draw(core, in: CGRect(x: quiet * scale,
                                               y: quiet * scale,
                                               width: moduleCount * scale,
                                               height: moduleCount * scale))
        }
    }
}
