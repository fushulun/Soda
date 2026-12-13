//
//  KugouNative.swift
//  Soda · 酷狗音乐原生扫码登录与歌单读取
//
//  扫码接口使用 web 签名，云端歌单使用 3116/11440 客户端身份与 android 签名。
//

import Foundation
import CryptoKit

enum KugouQRState {
    case waiting
    case scanned
    case expired
    case success(credentials: [String: String])
}

final class KugouNative {
    static let shared = KugouNative()

    private static let appID = "3116"
    private static let clientVersion = "11440"
    private static let qrAppID = "1001"
    private static let qrSrcAppID = "2919"
    private static let webSignKey = "NVPh5oo715z5DIWAeQlhMDsWXXQV4hwt"
    private static let androidSignKey = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"
    private static let browserUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
    private static let androidUA = "Android12;95;Android;en;WIFI;CUD9008;"

    private var device: [String: String] = [:]

    var credentials: [String: String] { device }

    func restore(_ value: [String: String]) { device = value }

    /// 缺少设备标识时补一份持久化标识，否则云端接口会拒绝。
    func prepareDevice() {
        if device["KUGOU_API_GUID"]?.isEmpty != false { device["KUGOU_API_GUID"] = UUID().uuidString }
        if device["KUGOU_API_MID"]?.isEmpty != false {
            let guid = device["KUGOU_API_GUID"] ?? UUID().uuidString
            let hex = Data(guid.utf8).md5Hex
            device["KUGOU_API_MID"] = UInt64(String(hex.prefix(15)), radix: 16).map(String.init) ?? hex
        }
        if device["dfid"]?.isEmpty != false { device["dfid"] = "-" }
    }

    private var mid: String { device["KUGOU_API_MID"] ?? "-" }
    private var dfid: String { device["dfid"] ?? "-" }

    private func baseParams() -> [String: String] {
        var params: [String: String] = [
            "dfid": dfid,
            "mid": mid,
            "uuid": "-",
            "appid": Self.appID,
            "clientver": Self.clientVersion,
            "clienttime": "\(Int(Date().timeIntervalSince1970))",
        ]
        if let userID = device["userid"], !userID.isEmpty, let token = device["token"], !token.isEmpty {
            params["userid"] = userID
            params["token"] = token
        }
        return params
    }

    private func signed(_ params: [String: String], body: String = "", web: Bool) -> [String: String] {
        var final = params
        let joined = final.keys.sorted().map { "\($0)=\(final[$0] ?? "")" }.joined()
        let key = web ? Self.webSignKey : Self.androidSignKey
        final["signature"] = "\(key)\(joined)\(body)\(key)".md5Hex
        return final
    }

    private func gateway(_ path: String, baseURL: String, params: [String: String],
                         body: Data? = nil, web: Bool, headers: [String: String]) async throws -> [String: Any] {
        prepareDevice()
        let bodyString = body.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let final = signed(params, body: bodyString, web: web)
        var request = URLRequest(url: URL(string: baseURL + path)!)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        var allHeaders = [
            "User-Agent": web ? Self.browserUA : Self.androidUA,
            "kg-rc": "1",
            "kg-thash": "5d816a0",
            "x-router": "login-user.kugou.com",
            "clienttime": final["clienttime"] ?? "",
        ]
        if web {
            allHeaders["User-Agent"] = Self.browserUA
        } else {
            allHeaders["mid"] = mid
            allHeaders["dfid"] = dfid
            if let token = device["token"] { allHeaders["token"] = token }
            if let userID = device["userid"] { allHeaders["userid"] = userID }
        }
        headers.forEach { allHeaders[$0.key] = $0.value }
        var comps = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
        comps.queryItems = final.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.url = comps.url
        allHeaders.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, _) = try await NativeHTTP.request(request)
        guard let json = NativeHTTP.object(data) else {
            throw NativeAuthError.invalidResponse("酷狗返回不是 JSON")
        }
        return json
    }

    // MARK: - 扫码

    func qrKey() async throws -> String {
        prepareDevice()
        let qrcodeText = "https://h5.kugou.com/apps/loginQRCode/html/index.html?appid=\(Self.appID)&"
        var params = baseParams()
        params["appid"] = Self.qrAppID
        params["type"] = "1"
        params["plat"] = "4"
        params["qrcode_txt"] = qrcodeText
        params["srcappid"] = Self.qrSrcAppID
        let json = try await gateway("/v2/qrcode", baseURL: "https://login-user.kugou.com",
                                     params: params, web: true, headers: [:])
        let key = Self.deepString(json, names: ["key", "qrcode"])
        guard !key.isEmpty else { throw NativeAuthError.invalidQR }
        return key
    }

    func qrScanURL(key: String) -> URL? {
        var comps = URLComponents(string: "https://h5.kugou.com/apps/loginQRCode/html/index.html")!
        comps.queryItems = [URLQueryItem(name: "qrcode", value: key)]
        return comps.url
    }

    func pollQR(key: String) async throws -> KugouQRState {
        var params = baseParams()
        params["plat"] = "4"
        params["appid"] = Self.appID
        params["srcappid"] = Self.qrSrcAppID
        params["qrcode"] = key
        let json = try await gateway("/v2/get_userinfo_qrcode", baseURL: "https://login-user.kugou.com",
                                     params: params, web: true, headers: [:])
        let status = Self.deepInt(json, names: ["status"])
        let token = Self.deepString(json, names: ["token", "user_token", "access_token"])
        let userID = Self.deepString(json, names: ["userid", "user_id", "uid"]).filter(\.isNumber)
        guard !token.isEmpty, !userID.isEmpty else {
            if status == 2 { return .scanned }
            if status == 3 { return .expired }
            return .waiting
        }
        prepareDevice()
        var credentials = device
        credentials["userid"] = userID
        credentials["token"] = token
        credentials["nickname"] = {
            let name = Self.deepString(json, names: ["nickname", "nick", "username", "uname"])
            return name.isEmpty ? "酷狗音乐用户 \(userID)" : name
        }()
        credentials["avatar"] = Self.deepString(json, names: ["avatar", "pic", "headpic"])
        credentials["vipType"] = "\(Self.deepInt(json, names: ["vip_type", "vipType", "viptype"]))"
        return .success(credentials: credentials)
    }

    // MARK: - 歌单

    func userPlaylists() async throws -> [NativePlaylist] {
        guard let userID = device["userid"], let token = device["token"],
              !userID.isEmpty, !token.isEmpty else { throw NativeAuthError.needLogin }
        prepareDevice()
        let body: [String: Any] = [
            "total_ver": 979,
            "type": 2,
            "page": 1,
            "pagesize": 200,
            "userid": Int(userID) ?? 0,
            "token": token,
        ]
        let bodyData = try NativeHTTP.json(body)
        var params = baseParams()
        params["total_ver"] = "979"
        params["type"] = "2"
        params["page"] = "1"
        params["pagesize"] = "200"
        params["userid"] = userID
        params["token"] = token
        let json = try await gateway("/v7/get_all_list", baseURL: "https://gateway.kugou.com",
                                     params: params, body: bodyData, web: false,
                                     headers: ["x-router": "cloudlist.service.kugou.com"])
        let data = json["data"] as? [String: Any] ?? json
        let arrays = [data["list"], data["lists"], data["info"]].compactMap { $0 as? [[String: Any]] }
        let items = arrays.flatMap { $0 }
        return items.compactMap { item in
            let rawID = Self.deepString(item, names: ["listid", "list_id", "id"])
            guard !rawID.isEmpty else { return nil }
            return NativePlaylist(
                id: "kugou:\(rawID)",
                name: Self.deepString(item, names: ["listname", "name", "title"]).isEmpty
                    ? "未命名歌单" : Self.deepString(item, names: ["listname", "name", "title"]),
                coverURL: {
                    let value = Self.deepString(item, names: ["pic", "cover", "img"])
                    return value.isEmpty ? nil : value
                }(),
                trackCount: Self.deepInt(item, names: ["songcount", "total", "trackCount"]),
                provider: .kugou
            )
        }
    }

    // MARK: - 工具

    private static func deepValue(_ value: Any?, names: [String]) -> Any? {
        let wanted = Set(names.map { $0.lowercased() })
        func walk(_ node: Any) -> Any? {
            if let dict = node as? [String: Any] {
                for (key, child) in dict where wanted.contains(key.lowercased()) { return child }
                for child in dict.values { if let found = walk(child) { return found } }
            } else if let array = node as? [Any] {
                for child in array { if let found = walk(child) { return found } }
            }
            return nil
        }
        guard let value else { return nil }
        return walk(value)
    }

    static func deepString(_ value: Any?, names: [String]) -> String {
        guard let found = deepValue(value, names: names) else { return "" }
        if let text = found as? String { return text }
        if let number = found as? NSNumber { return number.stringValue }
        return ""
    }

    static func deepInt(_ value: Any?, names: [String]) -> Int {
        NativeHTTP.number(deepValue(value, names: names))
    }
}

private extension String {
    var md5Hex: String {
        let digest = Insecure.MD5.hash(data: Data(utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

private extension Data {
    var md5Hex: String {
        let digest = Insecure.MD5.hash(data: self)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
