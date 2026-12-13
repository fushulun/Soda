//
//  QQNative.swift
//  Soda · QQ 音乐原生扫码登录与歌单读取
//
//  流程：ptqrshow 取二维码 → ptqrlogin 轮询 → check_sig 跳转链
//  → graph.qq.com OAuth 换 code → musicu.fcg 的 QQLogin 换 musickey。
//

import Foundation

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum QQQRState {
    case waiting
    case scanned
    case expired
    case error(String)
    case success(nickname: String, credentials: [String: String])
}

final class QQNative {
    static let shared = QQNative()

    private static let ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
    private let session: URLSession
    private var handshakeCookies: [HTTPCookie] = []
    private var jar: [String: String] = [:]
    private var qrsig = ""

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = HTTPCookieStorage()
        configuration.httpCookieAcceptPolicy = .always
        session = URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    var credentials: [String: String] { jar }
    var uin: String {
        let candidates = ["str_musicid", "uin", "p_uin", "wxuin"]
        for key in candidates {
            let raw = (jar[key] ?? "").replacingOccurrences(of: "o", with: "")
            let digits = raw.filter(\.isNumber)
            if !digits.isEmpty, digits != "0" { return digits }
        }
        return ""
    }

    func restore(_ value: [String: String]) { jar = value }

    // MARK: - Cookie 与请求

    private func collectCookies(from response: URLResponse) {
        guard let http = response as? HTTPURLResponse, let url = http.url else { return }
        var fields: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            fields[String(describing: key)] = (value as? [String])?.joined(separator: ", ") ?? String(describing: value)
        }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) where !cookie.name.isEmpty {
            handshakeCookies.removeAll { $0.name == cookie.name && $0.domain == cookie.domain && $0.path == cookie.path }
            if let expires = cookie.expiresDate, expires <= Date() { continue }
            handshakeCookies.append(cookie)
            jar[cookie.name] = cookie.value
        }
    }

    private func cookies(for url: URL, includeQRSignature: Bool = false) -> String {
        guard let host = url.host?.lowercased() else { return "" }
        let path = url.path.isEmpty ? "/" : url.path
        var pairs = handshakeCookies.filter { cookie in
            let domain = cookie.domain.lowercased()
            let bare = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
            let hostOK = host == bare || (domain.hasPrefix(".") && host.hasSuffix("." + bare))
            let pathOK = path == cookie.path || path.hasPrefix(cookie.path)
            return hostOK && pathOK && (!cookie.isSecure || url.scheme == "https")
                && (cookie.expiresDate.map { $0 > Date() } ?? true)
        }.sorted { $0.path.count > $1.path.count }
            .filter { !includeQRSignature || $0.name != "qrsig" }
            .map { "\($0.name)=\($0.value)" }
        if includeQRSignature, !qrsig.isEmpty { pairs.append("qrsig=\(qrsig)") }
        return pairs.joined(separator: "; ")
    }

    private func data(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var copy = request
        copy.timeoutInterval = 12
        let (body, response) = try await session.data(for: copy)
        guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
            throw NativeAuthError.invalidResponse("HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        collectCookies(from: response)
        return (body, http)
    }

    private func isQQURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "qq.com" || host.hasSuffix(".qq.com")
    }

    // MARK: - 扫码

    func fetchQRCode() async throws -> Data {
        qrsig = ""
        jar = [:]
        handshakeCookies = []
        var comps = URLComponents(string: "https://ssl.ptlogin2.qq.com/ptqrshow")!
        comps.queryItems = [
            URLQueryItem(name: "appid", value: "716027609"),
            URLQueryItem(name: "e", value: "2"),
            URLQueryItem(name: "l", value: "M"),
            URLQueryItem(name: "s", value: "3"),
            URLQueryItem(name: "d", value: "72"),
            URLQueryItem(name: "v", value: "4"),
            URLQueryItem(name: "t", value: String(format: "%.6f", Double.random(in: 0...1))),
            URLQueryItem(name: "daid", value: "383"),
            URLQueryItem(name: "pt_3rd_aid", value: "100497308"),
        ]
        var request = URLRequest(url: comps.url!)
        request.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
        request.setValue("https://xui.ptlogin2.qq.com/", forHTTPHeaderField: "Referer")
        let (image, _) = try await data(request)
        guard !qrsig.isEmpty, !image.isEmpty else { throw NativeAuthError.invalidQR }
        return image
    }

    func poll() async throws -> QQQRState {
        guard !qrsig.isEmpty else { return .expired }
        var comps = URLComponents(string: "https://ssl.ptlogin2.qq.com/ptqrlogin")!
        comps.queryItems = [
            URLQueryItem(name: "u1", value: "https://graph.qq.com/oauth2.0/login_jump"),
            URLQueryItem(name: "ptqrtoken", value: "\(Self.hash33(qrsig))"),
            URLQueryItem(name: "ptredirect", value: "0"),
            URLQueryItem(name: "h", value: "1"),
            URLQueryItem(name: "t", value: "1"),
            URLQueryItem(name: "g", value: "1"),
            URLQueryItem(name: "from_ui", value: "1"),
            URLQueryItem(name: "ptlang", value: "2052"),
            URLQueryItem(name: "action", value: "0-0-\(Int(Date().timeIntervalSince1970 * 1000))"),
            URLQueryItem(name: "js_ver", value: "22080914"),
            URLQueryItem(name: "js_type", value: "1"),
            URLQueryItem(name: "pt_uistyle", value: "40"),
            URLQueryItem(name: "aid", value: "716027609"),
            URLQueryItem(name: "daid", value: "383"),
            URLQueryItem(name: "pt_3rd_aid", value: "100497308"),
            URLQueryItem(name: "o1vId", value: "49283d5cbb01a744d46314da4608d929"),
        ]
        var request = URLRequest(url: comps.url!)
        request.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
        request.setValue("https://xui.ptlogin2.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("qrsig=\(qrsig)", forHTTPHeaderField: "Cookie")
        let (body, _) = try await data(request)
        guard let text = String(data: body, encoding: .utf8),
              let parsed = Self.parsePTUI(text) else {
            return .error("QQ 登录接口异常，请重试")
        }
        switch parsed.code {
        case "0":
            guard let url = parsed.url else { return .error("登录成功但凭证获取失败") }
            do { try await completeOAuth(redirectURL: url) }
            catch { return .error(error.localizedDescription) }
            let nickname = Self.usableNickname(parsed.nickname) ?? "QQ 音乐用户"
            return .success(nickname: nickname, credentials: jar)
        case "65", "68": return .expired
        case "67": return .scanned
        default: return .waiting
        }
    }

    // MARK: - OAuth

    private func completeOAuth(redirectURL: String) async throws {
        var current = redirectURL
        for _ in 0..<6 {
            guard let url = URL(string: current), isQQURL(url) else {
                throw NativeAuthError.invalidResponse("QQ 跳转地址无效")
            }
            var request = URLRequest(url: url)
            request.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
            request.setValue("https://xui.ptlogin2.qq.com/", forHTTPHeaderField: "Referer")
            request.setValue(cookies(for: url, includeQRSignature: url.path == "/check_sig"), forHTTPHeaderField: "Cookie")
            let (_, response) = try await data(request)
            guard (300...399).contains(response.statusCode),
                  let location = response.value(forHTTPHeaderField: "Location"),
                  let next = URL(string: location, relativeTo: url)?.absoluteURL else { break }
            current = next.absoluteString
        }

        let authURL = URL(string: "https://graph.qq.com/oauth2.0/authorize")!
        let graphKey = jar["p_skey"] ?? jar["skey"] ?? ""
        guard !graphKey.isEmpty else { throw NativeAuthError.needLogin }
        let fields: [String: String] = [
            "response_type": "code",
            "client_id": "100497308",
            "redirect_uri": "https://y.qq.com/portal/wx_redirect.html?login_type=1&surl=https://y.qq.com/",
            "scope": "all",
            "state": "state",
            "from_ptlogin": "1",
            "src": "1",
            "update_auth": "1",
            "openapi": "80901010_1030",
            "g_tk": "\(Self.hash5381(graphKey))",
            "auth_time": "\(Int(Date().timeIntervalSince1970 * 1000))",
            "ui": "DFEC5395-9E69-4D3E-96A6-300BB770874D",
        ]
        var authRequest = URLRequest(url: authURL)
        authRequest.httpMethod = "POST"
        authRequest.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        authRequest.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
        authRequest.setValue("https://graph.qq.com/", forHTTPHeaderField: "Referer")
        authRequest.setValue(cookies(for: authURL), forHTTPHeaderField: "Cookie")
        authRequest.httpBody = Data(NativeHTTP.form(fields).utf8)
        let (_, authResponse) = try await data(authRequest)
        guard (300...399).contains(authResponse.statusCode),
              let location = authResponse.value(forHTTPHeaderField: "Location"),
              let callback = URL(string: location, relativeTo: authURL)?.absoluteURL,
              isQQURL(callback),
              let code = Self.extractCode(from: callback.absoluteString), !code.isEmpty else {
            throw NativeAuthError.invalidResponse("QQ 授权未返回凭证")
        }

        let loginURL = URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!
        let body: [String: Any] = [
            "comm": ["g_tk": 5381, "platform": "yqq", "ct": 24, "cv": 0],
            "req": ["module": "QQConnectLogin.LoginServer", "method": "QQLogin", "param": ["code": code]],
        ]
        var loginRequest = URLRequest(url: loginURL)
        loginRequest.httpMethod = "POST"
        loginRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        loginRequest.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
        loginRequest.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        loginRequest.setValue(cookies(for: loginURL), forHTTPHeaderField: "Cookie")
        loginRequest.httpBody = try NativeHTTP.json(body)
        let (loginData, _) = try await data(loginRequest)
        guard let json = NativeHTTP.object(loginData),
              let req = json["req"] as? [String: Any],
              NativeHTTP.number(req["code"]) == 0,
              let info = req["data"] as? [String: Any] else {
            throw NativeAuthError.invalidResponse("QQ 音乐凭证换取失败")
        }
        if let musicKey = info["musickey"] as? String, !musicKey.isEmpty {
            jar["musickey"] = musicKey
            jar["qm_keyst"] = musicKey
            jar["qqmusic_key"] = musicKey
        }
        if let exact = info["str_musicid"] as? String, exact.filter(\.isNumber).count > 4 {
            jar["uin"] = exact
        } else if let musicID = info["musicid"], NativeHTTP.number(musicID) > 0 {
            jar["uin"] = "\(NativeHTTP.number(musicID))"
        }
        guard !uin.isEmpty else { throw NativeAuthError.invalidResponse("未取得 QQ 账号 ID") }
    }

    // MARK: - 歌单

    func userPlaylists() async throws -> [NativePlaylist] {
        guard !jar.isEmpty else { throw NativeAuthError.needLogin }
        let payload: [String: Any] = [
            "comm": ["g_tk": 5381, "platform": "yqq", "ct": 24, "cv": 0],
            "req": [
                "module": "music.musichallSong.PlayListDataServer",
                "method": "GetUserPlaylist",
                "param": ["uin": Int(uin) ?? 0, "offset": 0, "limit": 100],
            ],
        ]
        let url = URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.ua, forHTTPHeaderField: "User-Agent")
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue(NativeHTTP.cookieHeader(jar), forHTTPHeaderField: "Cookie")
        request.httpBody = try NativeHTTP.json(payload)
        let (body, _) = try await data(request)
        guard let json = NativeHTTP.object(body),
              let req = json["req"] as? [String: Any] else { return [] }
        let data = req["data"] as? [String: Any] ?? req
        let candidates = [data["created"], data["playlist"], data["list"], data["disslist"]]
        let items = candidates.compactMap { $0 as? [[String: Any]] }.flatMap { $0 }
        return items.compactMap { item in
            let rawID = NativeHTTP.string(item, names: ["tid", "dissid", "id", "playlist_id"])
            guard !rawID.isEmpty else { return nil }
            return NativePlaylist(
                id: "qq:\(rawID)",
                name: NativeHTTP.string(item, names: ["dissname", "name", "title"]),
                coverURL: NativeHTTP.string(item, names: ["imgurl", "cover", "picurl"]).isEmpty
                    ? nil : NativeHTTP.string(item, names: ["imgurl", "cover", "picurl"]),
                trackCount: NativeHTTP.number(item["songnum"] ?? item["trackCount"]),
                provider: .qq
            )
        }
    }

    // MARK: - 工具

    /// 手工解析 ptlogin 返回的 JSONP 引号参数，避免正则与转义互相干扰。
    private static func parsePTUI(_ text: String) -> (code: String, url: String?, nickname: String)? {
        guard let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")") else { return nil }
        let inner = Array(text[text.index(after: open)..<close])
        var parts: [String] = []
        var index = 0
        while index < inner.count {
            let quote = inner[index]
            guard quote == "\"" || quote == "'" else { index += 1; continue }
            index += 1
            var value = ""
            var escaped = false
            while index < inner.count {
                let char = inner[index]
                if escaped {
                    value.append(char)
                    escaped = false
                } else if char == "\\" {
                    escaped = true
                } else if char == quote {
                    index += 1
                    break
                } else {
                    value.append(char)
                }
                index += 1
            }
            parts.append(value)
        }
        guard parts.count >= 5 else { return nil }
        let url = parts.dropFirst().first { $0.hasPrefix("https://") || $0.hasPrefix("http://") }
        return (parts[0], url, parts.last ?? "")
    }

    private static func extractCode(from text: String) -> String? {
        guard let url = URL(string: text),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        return items.first { $0.name == "code" }?.value
    }

    private static func usableNickname(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        return text.removingPercentEncoding ?? text
    }

    static func hash33(_ text: String) -> Int {
        var e = 0.0
        for unit in text.utf16 { e = e + Double(toInt32Shift(e)) + Double(unit) }
        return Int(toInt32(e) & 0x7FFF_FFFF)
    }

    static func hash5381(_ text: String) -> Int {
        var e = 5381.0
        for unit in text.utf16 { e = e + Double(toInt32Shift(e)) + Double(unit) }
        return Int(toInt32(e) & 0x7FFF_FFFF)
    }

    private static func toInt32Shift(_ value: Double) -> Int32 { Int32(bitPattern: toUInt32(value) &* 32) }
    private static func toInt32(_ value: Double) -> Int32 { Int32(bitPattern: toUInt32(value)) }
    private static func toUInt32(_ value: Double) -> UInt32 {
        var result = value.truncatingRemainder(dividingBy: 4294967296.0)
        if result < 0 { result += 4294967296.0 }
        return UInt32(result)
    }
}
