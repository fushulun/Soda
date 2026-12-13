//
//  NeteaseNative.swift
//  Soda · 网易云音乐原生扫码登录与歌单读取
//
//  协议取自 Heartbeat 的 NeteaseClient / NeteaseCrypto：
//  weapi 用固定密钥与预计算 RSA 密文避免引入 BigInt；
//  eapi 用 AES-128-ECB 加密「路径 + 请求体 + MD5 摘要」。
//

import Foundation
import CommonCrypto
import CryptoKit

// MARK: - 请求加密

enum NativeNeteaseCrypto {
    private static let presetKey = "0CoJUm6Qyw8W8jud"
    private static let iv = "0102030405060708"
    private static let secretKey = "kumone2026abcDEF"
    private static let encSecKey =
        "38cef2efdbcc1cfd6a44d81620dae5d23091f50ef27e01a1b1bb7e998e0fde2d" +
        "7ab6002a9e79a3c195f661cbde80e21e6245997b11b54d28407115822f95d447" +
        "7cc06b5a77de46fab6568410abf1229abef81b4c8588f386149010d190bb0b04" +
        "f064be330bd877a4d4b99514febbdb4335b10744b13d9f7ee24d314d6e62cdc9"
    private static let eapiKey = "e82ckenh8dichen8"

    static func eapi(apiPath: String, payload: Data) -> [String: String] {
        let text = String(decoding: payload, as: UTF8.self)
        let message = "nobody\(apiPath)use\(text)md5forencrypt"
        let digest = Insecure.MD5.hash(data: Data(message.utf8))
            .map { String(format: "%02x", $0) }.joined()
        let plain = "\(apiPath)-36cd479b6b5-\(text)-36cd479b6b5-\(digest)"
        let encrypted = aes(Data(plain.utf8), key: eapiKey, iv: nil)
        return ["params": encrypted.map { String(format: "%02X", $0) }.joined()]
    }

    static func weapi(payload: Data) -> [String: String] {
        let first = aes(payload, key: presetKey, iv: iv).base64EncodedData()
        let second = aes(first, key: secretKey, iv: iv).base64EncodedString()
        return ["params": second, "encSecKey": encSecKey]
    }

    private static func aes(_ data: Data, key: String, iv: String?) -> Data {
        let keyData = Data(key.utf8)
        var output = Data(count: data.count + kCCBlockSizeAES128)
        var written = 0
        let options: CCOptions = iv == nil
            ? CCOptions(kCCOptionPKCS7Padding | kCCOptionECBMode)
            : CCOptions(kCCOptionPKCS7Padding)
        let ivData = iv.map { Data($0.utf8) }
        let status = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { src in
                keyData.withUnsafeBytes { keyPtr in
                    if let ivData {
                        return ivData.withUnsafeBytes { ivPtr in
                            CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES),
                                    options, keyPtr.baseAddress, keyData.count, ivPtr.baseAddress,
                                    src.baseAddress, data.count, out.baseAddress, out.count, &written)
                        }
                    }
                    return CCCrypt(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES),
                                   options, keyPtr.baseAddress, keyData.count, nil,
                                   src.baseAddress, data.count, out.baseAddress, out.count, &written)
                }
            }
        }
        guard status == kCCSuccess else { return Data() }
        return output.prefix(written)
    }
}

// MARK: - 登录服务

struct NeteaseQRResult {
    let key: String
    let qrURL: URL?
}

enum NeteaseQRState {
    case waiting
    case scanned
    case expired
    case success(nickname: String, cookies: [String: String])
}

final class NeteaseNative {
    static let shared = NeteaseNative()

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    private static let deviceID = UUID().uuidString.replacingOccurrences(of: "-", with: "")

    private var cookies: [String: String] = [:]

    var cookieHeader: String { NativeHTTP.cookieHeader(cookies) }
    var authenticationCookies: [String: String] { cookies }

    func restore(_ value: [String: String]) { cookies = value }

    private func absorb(_ response: HTTPURLResponse) {
        guard let setCookie = response.value(forHTTPHeaderField: "Set-Cookie") else { return }
        let parsed = NativeHTTP.cookieDictionary([setCookie], for: URL(string: "https://music.163.com")!)
        cookies.merge(parsed) { _, new in new }
    }

    /// 统一 EAPI 入口。返回的 JSON 原样交给调用方解析。
    func eapi(_ path: String, _ payload: [String: Any] = [:]) async throws -> [String: Any] {
        let now = Date().timeIntervalSince1970
        var header: [String: String] = [
            "os": "pc",
            "appver": "3.1.17.204416",
            "osver": "Microsoft-Windows-10-Professional-build-19045-64bit",
            "deviceId": Self.deviceID,
            "versioncode": "140",
            "buildver": String(Int(now)),
            "resolution": "1920x1080",
            "channel": "netease",
            "requestId": String(format: "%lld_%04d", Int64(now * 1000), Int.random(in: 0...9999)),
            "__csrf": cookies["__csrf"] ?? "",
        ]
        if let musicU = cookies["MUSIC_U"] { header["MUSIC_U"] = musicU }
        if let nmtid = cookies["NMTID"] { header["NMTID"] = nmtid }
        var body = payload
        body["header"] = header
        body["e_r"] = false
        let json = try NativeHTTP.json(body)
        let form = NativeNeteaseCrypto.eapi(apiPath: "/api" + path, payload: json)
        guard let url = URL(string: "https://interface.music.163.com/eapi\(path)") else {
            throw NativeAuthError.invalidResponse("接口地址无效")
        }
        let (data, response) = try await NativeHTTP.post(
            url,
            body: Data(NativeHTTP.form(form).utf8),
            headers: [
                "User-Agent": Self.userAgent,
                "Referer": "https://music.163.com",
                "Content-Type": "application/x-www-form-urlencoded",
                "Cookie": cookieHeader,
            ]
        )
        absorb(response)
        guard let object = NativeHTTP.object(data) else {
            throw NativeAuthError.invalidResponse("JSON 解析失败")
        }
        return object
    }

    func qrKey() async throws -> NeteaseQRResult {
        let object = try await eapi("/login/qrcode/unikey", ["type": 3])
        let key = object["unikey"] as? String ?? ""
        guard !key.isEmpty else { throw NativeAuthError.invalidQR }
        return NeteaseQRResult(
            key: key,
            qrURL: URL(string: "https://music.163.com/login?codekey=\(key)")
        )
    }

    /// 800 过期 / 801 等待 / 802 已扫 / 803 成功（Cookie 由 Set-Cookie 吸收）
    func qrCheck(key: String) async throws -> NeteaseQRState {
        let object = try await eapi("/login/qrcode/client/login", ["key": key, "type": 3])
        switch NativeHTTP.number(object["code"]) {
        case 803:
            let nickname = object["nickname"] as? String ?? ""
            guard cookies["MUSIC_U"]?.isEmpty == false else { throw NativeAuthError.needLogin }
            return .success(nickname: nickname.isEmpty ? "网易云用户" : nickname, cookies: authenticationCookies)
        case 802: return .scanned
        case 800: return .expired
        default: return .waiting
        }
    }

    /// 用给定 Cookie 在临时会话里验号，避免污染当前登录。
    static func verify(_ credentials: [String: String]) async throws -> NativeAccount {
        let client = NeteaseNative()
        client.restore(credentials)
        let object = try await client.eapi("/nuser/account/get")
        guard let profile = object["profile"] as? [String: Any],
              let uid = profile["userId"] as? NSNumber else {
            throw NativeAuthError.needLogin
        }
        let userID = uid.stringValue
        guard !userID.isEmpty, userID != "0" else { throw NativeAuthError.needLogin }
        return NativeAccount(
            provider: .netease,
            userID: userID,
            nickname: profile["nickname"] as? String ?? "网易云用户 \(userID)",
            avatarURL: profile["avatarUrl"] as? String,
            credentials: client.authenticationCookies
        )
    }

    func userPlaylists(userID: String) async throws -> [NativePlaylist] {
        let object = try await eapi("/user/playlist", [
            "uid": Int(userID) ?? 0,
            "limit": 2000,
            "offset": 0,
            "includeVideo": true,
        ])
        guard let items = object["playlist"] as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard let id = item["id"] as? NSNumber else { return nil }
            return NativePlaylist(
                id: "netease:\(id.stringValue)",
                name: item["name"] as? String ?? "未命名歌单",
                coverURL: (item["coverImgUrl"] as? String) ?? (item["picUrl"] as? String),
                trackCount: NativeHTTP.number(item["trackCount"]),
                provider: .netease
            )
        }
    }
}
