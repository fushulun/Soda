//
//  QishuiNative.swift
//  Soda · 汽水音乐原生扫码登录与歌单读取
//
//  使用官方 PC 扫码路由。/passport/* 请求走隔离的 WebKit 安全会话，
//  由页面内的官方 SDK 生成 msToken / account_sdk_source_info / a_bogus；
//  遇到 2046 安全验证时展示官方验证组件，完成后带 biz_params 重试。
//

import Combine
import CryptoKit
import Foundation
import WebKit

enum QishuiQRState {
    case waiting
    case scanned
    case processing
    case expired
    case success(credentials: [String: String])
}

@MainActor
final class QishuiNative: ObservableObject {
    static let shared = QishuiNative()

    /// 验证组件的页面，由登录面板以 sheet 呈现；nil 表示当前没有验证。
    @Published private(set) var verificationWebView: WKWebView?

    private static let pcHost = "https://api.qishui.com"
    private static let appHost = "https://beta-luna.douyin.com"
    private static let passportUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) SodaMusic/3.5.2 Chrome/136.0.7103.59 Electron/36.4.0 Safari/537.36"
    private static let pcUA = "LunaPC/3.0.0(290101097)"

    private var qrCookies: [String: String] = [:]
    private var qrToken = ""
    private var qrGeneration = UUID()
    private var passport: SodaQishuiPassportSession?

    private var deviceID: String {
        let key = "soda.qishui.deviceID"
        if let saved = UserDefaults.standard.string(forKey: key),
           saved.count == 16, saved.allSatisfy(\.isNumber) { return saved }
        let value = String(UInt64.random(in: 1_000_000_000_000_000...9_999_999_999_999_999))
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
    private var installID: String {
        let key = "soda.qishui.installID"
        if let saved = UserDefaults.standard.string(forKey: key),
           saved.count == 15, saved.allSatisfy(\.isNumber) { return saved }
        let value = String(UInt64.random(in: 100_000_000_000_000...999_999_999_999_999))
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
    /// 验证画像 ID 与客户端身份一样在重启间保持稳定，但不是账号凭证。
    private var portraitID: String {
        let key = "soda.qishui.portraitID"
        if let saved = UserDefaults.standard.string(forKey: key),
           saved.hasSuffix(".login"), UUID(uuidString: String(saved.dropLast(6))) != nil { return saved }
        let value = UUID().uuidString.lowercased() + ".login"
        UserDefaults.standard.set(value, forKey: key)
        return value
    }

    var credentials: [String: String] = [:]

    func restore(_ value: [String: String]) { credentials = value }

    // MARK: - 请求

    private func passportSession() -> SodaQishuiPassportSession {
        if let passport { return passport }
        let session = SodaQishuiPassportSession()
        passport = session
        return session
    }

    private func send(host: String, path: String, query: [String: String] = [:],
                      form: [String: String]? = nil, cookie: String = "",
                      passport: Bool = false) async throws -> ([String: Any], String) {
        var parameters = query
        var traceID = ""
        if passport {
            let trace = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            traceID = "00-\(trace)-\(trace.prefix(16))-01"
            parameters.merge([
                "aid": "386088",
                "passport_jssdk_version": "2.4.13",
                "passport_jssdk_type": "normal",
                "is_from_ttaccountsdk": "1",
                "language": "zh",
                "account_sdk_source": "web",
                "p_js_v": "2.4.13",
                "p_js_t": "pro",
                "p_zt": "3.3.5",
                "p_ver": "1.0.29",
                "p_bd": "1.0.0.41",
                "is_from_iesaccountsaas": "1",
                "request_host": "app%3A%2F%2Fresources",
                "is_new_login": "1",
                "device_platform": "PC",
                "version_code": "3.5.2",
                "device_id": deviceID,
                "did": deviceID,
                "install_id": installID,
                "iid": installID,
                "biz_trace_id": String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8)),
            ]) { _, current in current }
        }
        var comps = URLComponents(string: host + path)!
        comps.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: comps.url!)
        request.setValue(passport ? Self.passportUA : Self.pcUA, forHTTPHeaderField: "User-Agent")
        request.setValue(passport ? "application/json, text/javascript" : "application/json", forHTTPHeaderField: "Accept")
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        if let form {
            var encoded = URLComponents()
            encoded.queryItems = form.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            request.httpMethod = "POST"
            request.httpBody = encoded.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        if passport {
            request.setValue("app://resources/", forHTTPHeaderField: "Referer")
            request.setValue(portraitID, forHTTPHeaderField: "X-Tt-Passport-Verify-Portrait")
            request.setValue(parameters["biz_trace_id"], forHTTPHeaderField: "X-Tt-Passport-Trace-Id")
            request.setValue(traceID, forHTTPHeaderField: "X-Tt-Trace-Id")
            let jar = Self.parseCookie(cookie)
            request.setValue(jar["passport_csrf_token"] ?? jar["passport_csrf_token_default"] ?? "",
                             forHTTPHeaderField: "X-Tt-Passport-Csrf-Token")
            if let body = request.httpBody {
                request.setValue(body.md5Hex.uppercased(), forHTTPHeaderField: "X-Ss-Stub")
            }
        }

        // Passport 请求由官方 SDK 在页面内签名，原生只负责把请求交给同源的 XHR。
        if passport && SodaQishuiPassportSession.supportsPath(path) {
            let result = try await passportSession().send(request)
            return (result.body, result.cookieHeader)
        }

        let (data, response) = try await NativeHTTP.request(request)
        guard let json = NativeHTTP.object(data) else { throw NativeAuthError.invalidResponse("汽水返回不是 JSON") }
        let setCookie = response.value(forHTTPHeaderField: "Set-Cookie") ?? ""
        return (json, setCookie)
    }

    private static func parseCookie(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        for piece in text.split(separator: ";") {
            let pair = piece.split(separator: "=", maxSplits: 1)
            if pair.count == 2 {
                result[pair[0].trimmingCharacters(in: .whitespaces)] = String(pair[1])
            }
        }
        return result
    }

    private static func cookieHeader(_ cookies: [String: String]) -> String {
        cookies.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    private static func mergeCookies(_ cookies: inout [String: String], _ header: String) {
        for (key, value) in parseCookie(header) where !value.isEmpty { cookies[key] = value }
    }

    private static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    private var accountCookie: String {
        if let stored = credentials["cookie"], !stored.isEmpty { return stored }
        var jar = credentials.filter { $0.key != "cookie" && $0.key != "nickname" && $0.key != "avatar" }
        return jar.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    // MARK: - 扫码

    func qrCode() async throws -> URL {
        cancelLogin()
        let generation = qrGeneration
        let query = [
            "aid": "386088",
            "passport_jssdk_version": "2.4.13",
            "passport_jssdk_type": "normal",
            "is_from_ttaccountsdk": "1",
            "next": "https://api.qishui.com",
            "need_logo": "false",
            "need_short_url": "false",
            "is_new_login": "1",
        ]
        let (body, cookie) = try await send(host: Self.pcHost, path: "/passport/web/get_qrcode/",
                                            query: query, cookie: "", passport: true)
        try checkGeneration(generation)
        let data = body["data"] as? [String: Any] ?? body
        let token = data["token"] as? String ?? ""
        let index = data["qrcode_index_url"] as? String ?? ""
        guard !token.isEmpty, !index.isEmpty else { throw NativeAuthError.invalidQR }
        qrToken = token
        Self.mergeCookies(&qrCookies, cookie)
        guard var comps = URLComponents(string: index), comps.scheme == "https",
              let indexToken = comps.queryItems?.first(where: { $0.name == "token" })?.value,
              !indexToken.isEmpty else { throw NativeAuthError.invalidQR }
        comps.scheme = "https"
        comps.host = "bff-pc.qishui.com"
        comps.path = "/light/invoke/scan_login"
        comps.queryItems = [
            URLQueryItem(name: "token", value: indexToken),
            URLQueryItem(name: "os", value: "Windows"),
            URLQueryItem(name: "computer_name", value: "Soda"),
        ]
        // '+' 必须按表单语义转义，否则扫码页读到的 token 会少一段。
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = comps.url else { throw NativeAuthError.invalidQR }
        return url
    }

    func pollQRCode() async throws -> QishuiQRState {
        guard !qrToken.isEmpty else { return .expired }
        let generation = qrGeneration
        let query = [
            "aid": "386088",
            "passport_jssdk_version": "2.4.13",
            "passport_jssdk_type": "normal",
            "is_from_ttaccountsdk": "1",
        ]
        var form = [
            "token": qrToken,
            "need_logo": "false",
            "need_short_url": "false",
            "is_frontier": "true",
            "is_new_login": "1",
            "next": "https://api.qishui.com",
        ]
        var (body, received) = try await send(
            host: Self.pcHost, path: "/passport/web/check_qrconnect/",
            query: query, form: form, cookie: Self.cookieHeader(qrCookies), passport: true
        )
        try checkGeneration(generation)
        Self.mergeCookies(&qrCookies, received)

        var data = body["data"] as? [String: Any] ?? body
        var errorCode = NativeHTTP.number(data["error_code"] ?? body["error_code"])

        if errorCode == 2046 {
            // 平台要求安全验证：在同源 WebKit 页面里跑官方组件，用户完成后重试。
            let business = try await runVerification(body: body, generation: generation)
            form.merge(business) { old, _ in old }
            var retryQuery = query
            retryQuery["isResend"] = "true"
            (body, received) = try await send(
                host: Self.pcHost, path: "/passport/web/check_qrconnect/",
                query: retryQuery, form: form, cookie: Self.cookieHeader(qrCookies), passport: true
            )
            try checkGeneration(generation)
            Self.mergeCookies(&qrCookies, received)
            data = body["data"] as? [String: Any] ?? body
            errorCode = NativeHTTP.number(data["error_code"] ?? body["error_code"])
        }

        if let sessionCookie = data["session_cookie"] as? String {
            Self.mergeCookies(&qrCookies, sessionCookie)
        }
        let status = (data["status"] as? String ?? data["qr_status"] as? String ?? body["status"] as? String ?? "").lowercased()
        if ["expired", "cancelled", "canceled", "timeout"].contains(status) || [2, 10001].contains(errorCode) {
            return .expired
        }
        if errorCode != 0 { throw NativeAuthError.invalidResponse("汽水登录错误 \(errorCode)") }
        switch status {
        case "new", "unscanned", "": return .waiting
        case "1", "scanned", "scaned": return .scanned
        case "confirmed", "3", "success", "confirm":
            let session = qrCookies["sessionid"] ?? qrCookies["sessionid_ss"] ?? ""
            guard !session.isEmpty else { return .processing }
            let jar = qrCookies.filter { !$0.key.contains("csrf") }
            let sessionCookie = Self.cookieHeader(jar)
            let profile = try await profile(sessionID: session, cookie: sessionCookie)
            try checkGeneration(generation)
            var credentials = jar
            credentials["sessionid"] = session
            credentials["cookie"] = sessionCookie
            credentials["userid"] = NativeHTTP.string(profile, names: ["id", "user_id"])
            let name = NativeHTTP.string(profile, names: ["nickname", "name"])
            credentials["nickname"] = name.isEmpty ? "汽水音乐用户" : name
            credentials["avatar"] = NativeHTTP.string(profile, names: ["medium_avatar_url", "avatar_url", "avatar_thumb"])
            passport?.close()
            passport = nil
            return .success(credentials: credentials)
        default: return .waiting
        }
    }

    private func checkGeneration(_ generation: UUID) throws {
        try Task.checkCancellation()
        guard generation == qrGeneration else { throw CancellationError() }
    }

    /// 2046 决策 → 官方验证组件 → 重试所需的 biz_params。
    private func runVerification(body: [String: Any], generation: UUID) async throws -> [String: String] {
        var decision = body.merging(body["data"] as? [String: Any] ?? [:]) { _, data in data }
        decision["data"] = nil
        decision["verify_portrait_id"] = decision["verify_portrait_id"] ?? portraitID
        let general = [
            "device_id": deviceID, "install_id": installID, "did": deviceID, "iid": installID,
            "device_platform": "PC", "version_code": "3.5.2",
        ]

        // verify_center 场景要先展开 verify_ways 才能拿到完整决策。
        if Self.string(decision["verify_from"]) == "verify_center" {
            var payload = decision
            payload["aid"] = "386088"
            payload["is_login"] = nil
            for (key, value) in general { payload[key] = value }
            let expanded = try await send(
                host: Self.pcHost,
                path: "/passport/safe/pack_verify_ways_data/",
                query: ["aid": "386088"],
                form: Self.verificationParameters(payload, protectingIdentity: false),
                cookie: Self.cookieHeader(qrCookies),
                passport: true
            )
            try checkGeneration(generation)
            decision.merge(expanded.0["data"] as? [String: Any] ?? expanded.0) { _, value in value }
        }

        let business = try Self.verificationParameters(decision["biz_params"])
        let transport = passportSession()
        verificationWebView = transport.verificationView
        defer { verificationWebView = nil }
        do {
            try await transport.verify(decision, generalParameters: general)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw NativeAuthError.verificationFailed(error.localizedDescription)
        }
        try checkGeneration(generation)
        return business
    }

    /// 决策里的 biz_params 可能是对象、JSON 字符串或 query 字符串；
    /// 发送时剔除 token / sessionid / Cookie 等身份字段，避免重复或泄露。
    private static func verificationParameters(_ input: Any?, protectingIdentity: Bool = true) throws -> [String: String] {
        guard let input else { return [:] }
        let object: [String: Any]
        if let values = input as? [String: Any] {
            object = values
        } else if let text = input as? String {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [:] }
            if let data = text.data(using: .utf8),
               let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                object = values
            } else {
                guard text.contains("="), !text.trimmingCharacters(in: .whitespaces).hasPrefix("{") else {
                    throw NativeAuthError.invalidResponse("汽水验证参数无法解析")
                }
                guard let items = URLComponents(string: "https://api.qishui.com/?" + text)?.queryItems,
                      !items.isEmpty else { throw NativeAuthError.invalidResponse("汽水验证参数无法解析") }
                object = items.reduce(into: [:]) { $0[$1.name] = $1.value ?? "" }
            }
        } else {
            return [:]
        }
        let protected: Set<String> = ["token", "aid", "cookie", "sessionid", "sessionid_ss", "next",
                                      "device_id", "did", "install_id", "iid", "mstoken", "account_sdk_source_info"]
        return try object.reduce(into: [:]) { result, entry in
            guard !protectingIdentity || !protected.contains(entry.key.lowercased()) else { return }
            if JSONSerialization.isValidJSONObject(entry.value) {
                result[entry.key] = String(decoding: try JSONSerialization.data(withJSONObject: entry.value), as: UTF8.self)
            } else {
                result[entry.key] = Self.string(entry.value)
            }
        }
    }

    func cancelVerification() {
        passport?.cancelVerification()
        verificationWebView = nil
    }

    func cancelLogin() {
        qrGeneration = UUID()
        qrCookies = [:]
        qrToken = ""
        verificationWebView = nil
        passport?.close()
        passport = nil
    }

    private func profile(sessionID: String, cookie: String) async throws -> [String: Any] {
        let (body, _) = try await send(host: Self.pcHost, path: "/luna/pc/me",
                                       query: ["aid": "386088", "iid": installID, "device_platform": "PC", "version_code": "30020100"],
                                       cookie: cookie)
        return (body["data"] as? [String: Any]) ?? body
    }

    // MARK: - 歌单

    func userPlaylists() async throws -> [NativePlaylist] {
        guard credentials["sessionid"]?.isEmpty == false else { throw NativeAuthError.needLogin }
        var cursor = ""
        var seen = Set<String>()
        var result: [NativePlaylist] = []
        for _ in 0..<20 {
            let (body, _) = try await send(
                host: Self.pcHost,
                path: "/luna/pc/me/playlist",
                query: [
                    "aid": "386088",
                    "iid": installID,
                    "version_code": "30020100",
                    "cursor": cursor,
                    "count": "50",
                ],
                cookie: accountCookie
            )
            for item in body["playlists"] as? [[String: Any]] ?? [] {
                let rawID = NativeHTTP.string(item, names: ["id", "playlist_id", "listid"])
                guard !rawID.isEmpty, seen.insert(rawID).inserted else { continue }
                let name = NativeHTTP.string(item, names: ["name", "title"])
                let cover = NativeHTTP.string(item, names: ["cover", "pic", "cover_url"])
                result.append(NativePlaylist(
                    id: "qishui:\(rawID)",
                    name: name.isEmpty ? "未命名歌单" : name,
                    coverURL: cover.isEmpty ? nil : cover,
                    trackCount: NativeHTTP.number(item["track_count"] ?? item["total"]),
                    provider: .qishui
                ))
            }
            guard NativeHTTP.number(body["has_more"]) == 1 else { break }
            let next = NativeHTTP.string(body, names: ["next_cursor", "cursor"])
            guard !next.isEmpty, next != cursor else { break }
            cursor = next
        }
        return result
    }
}

private extension Data {
    var md5Hex: String {
        let digest = Insecure.MD5.hash(data: self)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
