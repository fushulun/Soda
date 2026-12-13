//
//  NativeAuthCore.swift
//  Soda · 原生四平台登录的共享模型与存储
//
//  这里不依赖 MusicFree 插件。账号凭证与插件账号分开存放，
//  保存在本应用钥匙串里，不写 UserDefaults、不进日志。
//

import Foundation
import Combine
import Security
import CoreImage
#if canImport(UIKit)
import UIKit
#endif

// MARK: - 平台与账号

enum NativeProvider: String, Codable, CaseIterable, Identifiable {
    case netease, qq, kugou, qishui

    var id: String { rawValue }

    var name: String {
        switch self {
        case .netease: return "网易云音乐"
        case .qq: return "QQ 音乐"
        case .kugou: return "酷狗音乐"
        case .qishui: return "汽水音乐"
        }
    }

    var symbol: String {
        switch self {
        case .netease: return "music.note"
        case .qq: return "music.note.list"
        case .kugou: return "waveform"
        case .qishui: return "drop.fill"
        }
    }

    var tint: UInt32 {
        switch self {
        case .netease: return 0xE23B3B
        case .qq: return 0x31C27C
        case .kugou: return 0x2CA9E1
        case .qishui: return 0x3BE87B
        }
    }
}

struct NativeAccount: Codable, Equatable, Identifiable {
    var provider: NativeProvider
    var userID: String
    var nickname: String
    var avatarURL: String?
    /// 平台自己的登录态：网易云是 Cookie，QQ 是 Cookie 集合，
    /// 酷狗是 userid/token，汽水是 sessionid 等。
    var credentials: [String: String]
    var loggedInAt: Date = Date()

    var id: String { "\(provider.rawValue):\(userID)" }

    /// 打印或展示时用的安全摘要，绝不输出凭证本身。
    var safeDescription: String { "\(provider.name) · \(nickname)" }
}

struct NativePlaylist: Identifiable, Hashable {
    let id: String
    let name: String
    let coverURL: String?
    let trackCount: Int
    let provider: NativeProvider
}

enum NativeAuthError: LocalizedError {
    case invalidQR
    case expiredQR
    case needLogin
    case verificationRequired
    case verificationFailed(String)
    case invalidResponse(String)
    case storage(OSStatus)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .invalidQR: return "二维码无效，请重新获取"
        case .expiredQR: return "二维码已过期，请重新获取"
        case .needLogin: return "登录已失效，请重新登录"
        case .verificationRequired: return "该账号触发了平台安全验证，请在官方 App 中完成验证后重试"
        case .verificationFailed(let detail): return "安全验证未完成：\(detail)"
        case .invalidResponse(let detail): return "平台返回异常：\(detail)"
        case .storage(let code): return "凭证保存失败（\(code)）"
        case .message(let text): return text
        }
    }
}

// MARK: - 钥匙串

enum NativeCredentialStore {
    private static let service = "com.soda.native-accounts"
    private static let account = "accounts.v1"

    static func load() -> [NativeAccount] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return [] }
        return (try? JSONDecoder().decode([NativeAccount].self, from: data)) ?? []
    }

    @discardableResult
    static func save(_ accounts: [NativeAccount]) -> Bool {
        guard let data = try? JSONEncoder().encode(accounts) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }
}

// MARK: - 账号管理

@MainActor
final class NativeAccountStore: ObservableObject {
    static let shared = NativeAccountStore()

    @Published private(set) var accounts: [NativeAccount] = []
    @Published private(set) var currentID: String?

    private let currentKey = "soda.native.currentAccount"

    private init() {
        accounts = NativeCredentialStore.load()
        currentID = UserDefaults.standard.string(forKey: currentKey)
        if let currentID, !accounts.contains(where: { $0.id == currentID }) {
            self.currentID = nil
        }
    }

    func account(for provider: NativeProvider) -> NativeAccount? {
        if let currentID, let current = accounts.first(where: { $0.id == currentID }), current.provider == provider {
            return current
        }
        return accounts.filter { $0.provider == provider }.max { $0.loggedInAt < $1.loggedInAt }
    }

    func account(id: String) -> NativeAccount? { accounts.first { $0.id == id } }

    func isLoggedIn(_ provider: NativeProvider) -> Bool { account(for: provider) != nil }

    /// 同一个平台允许保存多个账号；登录成功后成为该平台的当前账号。
    @discardableResult
    func save(_ account: NativeAccount) -> Bool {
        var next = accounts.filter { $0.id != account.id }
        next.append(account)
        guard NativeCredentialStore.save(next) else { return false }
        accounts = next
        select(id: account.id)
        return true
    }

    func select(id: String) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        currentID = id
        UserDefaults.standard.set(id, forKey: currentKey)
    }

    func remove(id: String) {
        let next = accounts.filter { $0.id != id }
        guard NativeCredentialStore.save(next) else { return }
        accounts = next
        if currentID == id {
            currentID = nil
            UserDefaults.standard.removeObject(forKey: currentKey)
        }
    }

    func removeAll() {
        guard NativeCredentialStore.save([]) else { return }
        accounts = []
        currentID = nil
        UserDefaults.standard.removeObject(forKey: currentKey)
    }
}

// MARK: - 二维码图片

enum NativeQRImage {
    /// 用系统 CIQRCodeGenerator 把扫码文本画成图片，不引入第三方依赖。
    static func make(from text: String) -> Data? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator"),
              let bytes = text.data(using: .utf8) else { return nil }
        filter.setValue(bytes, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let image = filter.outputImage else { return nil }
        let scale = 8.0
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        #if canImport(UIKit)
        return UIImage(cgImage: cgImage).pngData()
        #else
        return nil
        #endif
    }
}

// MARK: - HTTP 辅助

enum NativeHTTP {
    static let formAllowed: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-._~")
        return set
    }()

    static func form(_ params: [String: String]) -> String {
        params.map { pair in
            let k = pair.key.addingPercentEncoding(withAllowedCharacters: formAllowed) ?? pair.key
            let v = pair.value.addingPercentEncoding(withAllowedCharacters: formAllowed) ?? pair.value
            return "\(k)=\(v)"
        }.joined(separator: "&")
    }

    static func json(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func cookieDictionary(_ headers: [String], for url: URL = URL(string: "https://music.163.com")!) -> [String: String] {
        let fields = ["Set-Cookie": headers.joined(separator: ", ")]
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
        return Dictionary(uniqueKeysWithValues: cookies.map { ($0.name, $0.value) })
    }

    static func cookieHeader(_ cookies: [String: String]) -> String {
        cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    static func request(_ request: URLRequest, timeout: TimeInterval = 12) async throws -> (Data, HTTPURLResponse) {
        var copy = request
        copy.timeoutInterval = timeout
        let (data, response) = try await URLSession.shared.data(for: copy)
        guard let http = response as? HTTPURLResponse else {
            throw NativeAuthError.invalidResponse("不是 HTTP 响应")
        }
        guard (200..<400).contains(http.statusCode) else {
            throw NativeAuthError.invalidResponse("HTTP \(http.statusCode)")
        }
        return (data, http)
    }

    static func get(_ url: URL, headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        return try await Self.request(req)
    }

    static func post(_ url: URL, body: Data, headers: [String: String]) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = body
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        return try await Self.request(req)
    }

    /// 从 JSON 中按候选键名取字符串（平台字段名经常变）。
    static func string(_ value: Any?, names: [String]) -> String {
        guard let dict = value as? [String: Any] else { return "" }
        for name in names {
            if let text = dict[name] as? String, !text.isEmpty { return text }
            if let number = dict[name] as? NSNumber, name.lowercased().contains("id") {
                return number.stringValue
            }
        }
        return ""
    }

    static func number(_ value: Any?) -> Int {
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double) }
        if let text = value as? String { return Int(text) ?? 0 }
        if let number = value as? NSNumber { return number.intValue }
        return 0
    }
}
