//
//  MFAccountStore.swift
//  MusicFree 插件的账号：cookie 变量 + 登录会话 + 账号信息
//
//  插件的账号契约（实测 netease 1.9.64）：
//   · userVariables: [{ key, name, hint }]  —— cookie 输入项，通过 env.userVariables 注入
//   · loginMethods:  [{ key, name }]        —— 登录方式（目前都是 qrcode）
//   · getLoginSession()   -> { session, qrText, expiresIn, hint }
//   · pollLoginStatus(session) -> { status, session?, accountInfo? }
//

import Foundation
import Combine

struct MFUserVariable: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let name: String
    let hint: String
}

struct MFLoginMethod: Identifiable, Equatable {
    var id: String { key }
    let key: String
    let name: String
}

struct MFLoginSession {
    let session: String
    let qrText: String?
    let expiresIn: Double
    let hint: String?
}

struct MFAccountInfo: Equatable {
    var nickname: String?
    var avatar: String?
    var vip: Bool
    var raw: String
}

struct MFAccount: Codable, Equatable {
    var pluginID: String
    var platform: String
    var nickname: String? = nil
    var avatar: String? = nil
    var session: String? = nil
    var variables: [String: String] = [:]
    var loggedInAt: Double? = nil
    /// 登录态被判定失效（nil / false = 正常）
    var expired: Bool? = nil
}

@MainActor
final class MFAccountStore: ObservableObject {

    static let shared = MFAccountStore()

    @Published private var accounts: [String: MFAccount] = [:]

    private let key = "soda.mfAccounts.v1"

    private init() { load() }

    func account(for pluginID: String) -> MFAccount? { accounts[pluginID] }

    func variables(for pluginID: String) -> [String: String] {
        accounts[pluginID]?.variables ?? [:]
    }

    func isLoggedIn(_ pluginID: String) -> Bool {
        accounts[pluginID]?.session?.isEmpty == false
    }

    func saveVariables(_ values: [String: String], pluginID: String, platform: String) {
        var account = accounts[pluginID] ?? MFAccount(pluginID: pluginID,
                                                      platform: platform,
                                                      variables: [:])
        account.variables = values
        accounts[pluginID] = account
        persist()
    }

    func saveSession(_ session: String, pluginID: String, platform: String, info: MFAccountInfo?) {
        var account = accounts[pluginID] ?? MFAccount(pluginID: pluginID,
                                                      platform: platform,
                                                      variables: [:])
        account.session = session
        account.loggedInAt = Date().timeIntervalSince1970
        account.expired = nil
        if let info {
            account.nickname = info.nickname
            account.avatar = info.avatar
        }
        accounts[pluginID] = account
        persist()
    }

    /// 扫码成功后把 session 合并进插件要的 Cookie 变量
    func mergeVariable(_ key: String, value: String, pluginID: String, platform: String) {
        var account = accounts[pluginID] ?? MFAccount(pluginID: pluginID,
                                                      platform: platform,
                                                      variables: [:])
        account.variables[key] = value
        accounts[pluginID] = account
        persist()
    }

    /// 只更新账号展示信息，不动 session
    func updateProfile(_ info: MFAccountInfo, pluginID: String) {
        guard var account = accounts[pluginID] else { return }
        account.nickname = info.nickname
        account.avatar = info.avatar
        accounts[pluginID] = account
        persist()
    }

    func isExpired(_ pluginID: String) -> Bool {
        accounts[pluginID]?.expired == true
    }

    /// 连续验证失败计数（内存里，不落盘）
    private var failureCounts: [String: Int] = [:]

    /// 验证成功：清计数、清过期标记
    func registerVerificationSuccess(_ pluginID: String) {
        failureCounts.removeValue(forKey: pluginID)
        clearExpired(pluginID)
    }

    /// 验证失败：只有「连续 2 次」且「登录超过 60 秒」才真的标过期。
    /// 刚扫码完成时插件那边可能还没准备好，一次探不到不代表掉线。
    @discardableResult
    func registerVerificationFailure(_ pluginID: String, message: String? = nil) -> Bool {
        let count = (failureCounts[pluginID] ?? 0) + 1
        failureCounts[pluginID] = count

        let loggedInAt = accounts[pluginID]?.loggedInAt ?? 0
        let settled = Date().timeIntervalSince1970 - loggedInAt > 60
        let looksExpired = message.map { MFAccountStore.looksLikeExpired($0) } ?? true

        if count >= 2, settled, looksExpired {
            markExpired(pluginID)
            return true
        }
        return false
    }

    func markExpired(_ pluginID: String) {
        guard var account = accounts[pluginID], account.session?.isEmpty == false else { return }
        guard account.expired != true else { return }
        account.expired = true
        accounts[pluginID] = account
        persist()
    }

    func clearExpired(_ pluginID: String) {
        guard var account = accounts[pluginID], account.expired != nil else { return }
        account.expired = nil
        accounts[pluginID] = account
        persist()
    }

    /// 错误文案像不像"登录过期"
    static func looksLikeExpired(_ text: String) -> Bool {
        let keywords = ["登录", "未登录", "cookie", "Cookie", "token", "Token",
                        "401", "unauthorized", "Unauthorized", "失效", "过期", "重新登录"]
        return keywords.contains { text.contains($0) }
    }

    func logout(_ pluginID: String) {
        failureCounts.removeValue(forKey: pluginID)
        guard var account = accounts[pluginID] else { return }
        account.session = nil
        account.nickname = nil
        account.avatar = nil
        account.loggedInAt = nil
        account.expired = nil
        accounts[pluginID] = account
        persist()
    }

    func clearAll() {
        accounts.removeAll()
        persist()
    }

    func clear(_ pluginID: String) {
        accounts.removeValue(forKey: pluginID)
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: MFAccount].self, from: data) else { return }
        accounts = saved
    }
}
