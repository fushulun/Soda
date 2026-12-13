//
//  NativeAuthCoordinator.swift
//  Soda · 把四个平台的扫码流程收敛成一套 UI 状态
//

import Foundation
import Security

@MainActor
final class NativeAuthCoordinator: ObservableObject {
    static let shared = NativeAuthCoordinator()

    @Published private(set) var provider: NativeProvider = .netease
    @Published private(set) var qrImageData: Data?
    @Published private(set) var status = ""
    @Published private(set) var isPolling = false
    @Published private(set) var errorMessage: String?

    private var pollTask: Task<Void, Never>?
    private var neteaseKey = ""
    private var kugouKey = ""

    func start(_ provider: NativeProvider) async {
        cancel()
        self.provider = provider
        errorMessage = nil
        isPolling = true
        status = "正在获取二维码…"

        do {
            switch provider {
            case .netease:
                let qr = try await NeteaseNative.shared.qrKey()
                neteaseKey = qr.key
                qrImageData = qr.qrURL.flatMap { NativeQRImage.make(from: $0.absoluteString) }
                status = "用网易云音乐 App 扫码"
            case .qq:
                qrImageData = try await QQNative.shared.fetchQRCode()
                status = "用 QQ 或 QQ 音乐 App 扫码"
            case .kugou:
                kugouKey = try await KugouNative.shared.qrKey()
                qrImageData = KugouNative.shared.qrScanURL(key: kugouKey).flatMap { NativeQRImage.make(from: $0.absoluteString) }
                status = "用酷狗音乐 App 扫码"
            case .qishui:
                let url = try await QishuiNative.shared.qrCode()
                qrImageData = NativeQRImage.make(from: url.absoluteString)
                status = "用汽水音乐 App 扫码"
            }
            startPolling(provider)
        } catch {
            isPolling = false
            errorMessage = error.localizedDescription
            status = ""
        }
    }

    func cancel() {
        pollTask?.cancel()
        pollTask = nil
        isPolling = false
        qrImageData = nil
        neteaseKey = ""
        kugouKey = ""
        QishuiNative.shared.cancelLogin()
    }

    private func startPolling(_ provider: NativeProvider) {
        pollTask = Task { [weak self] in
            for _ in 0..<40 {
                try? await Task.sleep(for: .seconds(3))
                guard let self, !Task.isCancelled else { return }
                do {
                    let outcome = try await self.pollOnce(provider)
                    switch outcome {
                    case .waiting:
                        self.status = "等待扫码"
                    case .scanned:
                        self.status = "已扫码，请在 App 里确认"
                    case .processing:
                        self.status = "正在确认登录…"
                    case .expired:
                        self.cancel()
                        self.errorMessage = NativeAuthError.expiredQR.errorDescription
                        return
                    case .verification:
                        self.cancel()
                        self.errorMessage = NativeAuthError.verificationRequired.errorDescription
                        return
                    case .success(let account):
                        guard NativeAccountStore.shared.save(account) else {
                            self.errorMessage = NativeAuthError.storage(errSecParam).errorDescription
                            self.isPolling = false
                            return
                        }
                        self.cancel()
                        self.status = "已登录 \(account.nickname)"
                        return
                    }
                } catch is CancellationError {
                    return
                } catch NativeAuthError.verificationFailed(let detail) {
                    self.errorMessage = NativeAuthError.verificationFailed(detail).errorDescription
                    self.cancel()
                    return
                } catch NativeAuthError.verificationRequired {
                    self.errorMessage = NativeAuthError.verificationRequired.errorDescription
                    self.cancel()
                    return
                } catch {
                    // 后台/弱网造成的瞬时失败继续轮询，避免一次抖动就中断扫码。
                    continue
                }
            }
            self?.cancel()
            self?.errorMessage = NativeAuthError.expiredQR.errorDescription
        }
    }

    private enum PollOutcome {
        case waiting, scanned, processing, expired, verification
        case success(NativeAccount)
    }

    private func pollOnce(_ provider: NativeProvider) async throws -> PollOutcome {
        switch provider {
        case .netease:
            switch try await NeteaseNative.shared.qrCheck(key: neteaseKey) {
            case .waiting: return .waiting
            case .scanned: return .scanned
            case .expired: return .expired
            case .success(let nickname, let cookies):
                let account = try await NeteaseNative.verify(cookies)
                var verified = account
                verified.nickname = nickname.isEmpty ? account.nickname : nickname
                return .success(verified)
            }
        case .qq:
            switch try await QQNative.shared.poll() {
            case .waiting: return .waiting
            case .scanned: return .scanned
            case .expired: return .expired
            case .error(let text): throw NativeAuthError.message(text)
            case .success(let nickname, let credentials):
                let userID = QQNative.shared.uin
                guard !userID.isEmpty else { throw NativeAuthError.invalidResponse("未取得 QQ 账号 ID") }
                return .success(NativeAccount(provider: .qq, userID: userID, nickname: nickname,
                                              credentials: credentials))
            }
        case .kugou:
            switch try await KugouNative.shared.pollQR(key: kugouKey) {
            case .waiting: return .waiting
            case .scanned: return .scanned
            case .expired: return .expired
            case .success(let credentials):
                let userID = credentials["userid"] ?? ""
                guard !userID.isEmpty else { throw NativeAuthError.invalidResponse("未取得酷狗账号 ID") }
                return .success(NativeAccount(provider: .kugou, userID: userID,
                                              nickname: credentials["nickname"] ?? "酷狗音乐用户",
                                              avatarURL: credentials["avatar"],
                                              credentials: credentials))
            }
        case .qishui:
            do {
                switch try await QishuiNative.shared.pollQRCode() {
                case .waiting: return .waiting
                case .scanned: return .scanned
                case .processing: return .processing
                case .expired: return .expired
                case .success(let credentials):
                    return .success(NativeAccount(provider: .qishui,
                                                  userID: credentials["userid"] ?? "",
                                                  nickname: credentials["nickname"] ?? "汽水音乐用户",
                                                  avatarURL: credentials["avatar"],
                                                  credentials: credentials))
                }
            } catch NativeAuthError.verificationRequired {
                return .verification
            }
        }
    }

    /// 每次进页面都按账号自己的凭证读取歌单，不依赖当前平台或插件。
    @MainActor static func playlists(for account: NativeAccount) async throws -> [NativePlaylist] {
        switch account.provider {
        case .netease:
            let client = NeteaseNative()
            client.restore(account.credentials)
            return try await client.userPlaylists(userID: account.userID)
        case .qq:
            let client = QQNative()
            client.restore(account.credentials)
            return try await client.userPlaylists()
        case .kugou:
            let client = KugouNative()
            client.restore(account.credentials)
            return try await client.userPlaylists()
        case .qishui:
            let client = QishuiNative()
            client.restore(account.credentials)
            return try await client.userPlaylists()
        }
    }
}
