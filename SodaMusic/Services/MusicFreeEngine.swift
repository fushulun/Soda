//
//  MusicFreeEngine.swift
//  MusicFree 插件宿主（JavaScriptCore）
//
//  和洛雪 LX 不是一回事：
//   · LX：globalThis.lx + lx.on(EVENT_NAMES.request)，只做解析
//   · MusicFree：普通 JS 模块，module.exports 上平铺 search / getMediaSource / getLyric …
//  插件唯一的外部依赖是 require('axios')，所以这里用「迷你 axios + Swift 注入的 __http」顶上。
//

import Foundation
import JavaScriptCore
import Combine

// MARK: - 模型

struct MFPlugin: Identifiable, Codable, Equatable {
    var id: String              // UUID
    var name: String
    var platform: String        // kuwo / qq / wy …
    var version: String
    var author: String?
    var desc: String?
    var fileName: String
    var searchTypes: [String]
    var enabled: Bool = true
}

struct MFMusic: Identifiable, Equatable {
    let id: String              // platform_itemId
    let title: String
    let artist: String
    let album: String
    let artwork: String?
    let duration: TimeInterval
    let platform: String
    /// 原样保留的 musicItem JSON，调 getMediaSource 时要原封不动传回去
    let rawJSON: String
}

struct MFSheet: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let artwork: String?
    let worksNum: Int
    let rawJSON: String
}

struct MFLyric {
    let main: String
    let translation: String?
}

struct MFMediaSource {
    let url: URL
    let headers: [String: String]
}

enum MFError: LocalizedError {
    case fileUnreadable
    case compileFailed(String)
    case noExports
    case methodMissing(String)
    case jsError(String)
    case invalidResult(String)

    var errorDescription: String? {
        switch self {
        case .fileUnreadable:       return "插件文件读不出来"
        case .compileFailed(let s): return "插件执行失败：\(s)"
        case .noExports:            return "插件没有导出 module.exports"
        case .methodMissing(let m): return "插件没有实现 \(m)"
        case .jsError(let s):       return "插件报错：\(s)"
        case .invalidResult(let s): return "插件返回了无法使用的结果：\(s)"
        }
    }
}

// MARK: - 引擎

@MainActor
final class MusicFreeEngine: ObservableObject {

    static let shared = MusicFreeEngine()

    @Published private(set) var plugins: [MFPlugin] = []

    private var runtimes: [String: Runtime] = [:]
    /// 已经尝试过恢复登录态（每个插件每次进程一次）
    private var restoredPlugins: Set<String> = []
    private let folder: URL

    private final class Runtime {
        let context: JSContext
        let timers: JSCTimerHub
        var methods: JSValue?
        init(context: JSContext) {
            self.context = context
            self.timers = JSCTimerHub(context: context)
            self.timers.install()
        }
    }

    private final class OnceFlag {
        private var done = false
        func tryClaim() -> Bool { if done { return false }; done = true; return true }
    }

    private init() {
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MFPlugins", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        loadIndex()
    }

    // MARK: 插件管理

    @discardableResult
    func importPlugin(from url: URL) async throws -> MFPlugin {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url),
              let script = String(data: data, encoding: .utf8) else {
            throw MFError.fileUnreadable
        }

        let id = UUID().uuidString
        let fileName = "\(id).js"
        try data.write(to: folder.appendingPathComponent(fileName), options: .atomic)

        // 800KB~1MB 的混淆脚本首次执行约 1 秒：放后台，别冻住主线程
        let fallbackName = url.deletingPathExtension().lastPathComponent
        let meta = await Self.probeMetadata(script: script, fallbackName: fallbackName)

        let plugin = MFPlugin(id: id,
                              name: meta.name,
                              platform: meta.platform,
                              version: meta.version,
                              author: meta.author,
                              desc: meta.desc,
                              fileName: fileName,
                              searchTypes: meta.searchTypes)

        plugins.append(plugin)
        saveIndex()
        return plugin
    }

    // MARK: 后台元信息探测

    private typealias Meta = (name: String, platform: String, version: String,
                              author: String?, desc: String?, searchTypes: [String])

    private static func probeMetadata(script: String, fallbackName: String) async -> Meta {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: probeSync(script: script, fallbackName: fallbackName))
            }
        }
    }

    /// 在独立线程跑一份"只读元信息"的上下文：不给网络、不保留 runtime
    nonisolated private static func probeSync(script: String, fallbackName: String) -> Meta {
        let fallback: Meta = (fallbackName, "unknown", "1.0.0", nil, nil, ["music"])
        guard let context = JSContext() else { return fallback }

        let timers = JSCTimerHub(context: context)
        timers.install()
        _ = timers   // 活到函数结束就行

        let console = JSValue(newObjectIn: context)
        let noop: @convention(block) (JSValue) -> Void = { _ in }
        for key in ["log", "info", "warn", "error"] {
            console?.setObject(noop, forKeyedSubscript: key as NSString)
        }
        context.setObject(console, forKeyedSubscript: "console" as NSString)

        let exports = JSValue(newObjectIn: context)!
        let module = JSValue(newObjectIn: context)!
        module.setObject(exports, forKeyedSubscript: "exports" as NSString)
        context.setObject(module, forKeyedSubscript: "module" as NSString)
        context.setObject(exports, forKeyedSubscript: "exports" as NSString)

        // 元信息探测不需要用户变量，给个空对象占位就行
        let env = JSValue(newObjectIn: context)!
        let variableObject = JSValue(newObjectIn: context)!
        env.setObject(variableObject, forKeyedSubscript: "userVariables" as NSString)
        context.setObject(env, forKeyedSubscript: "env" as NSString)

        let utils = JSValue(newObjectIn: context)!
        let randomBlock: @convention(block) (Int) -> String = { n in
            String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(max(1, n)))
        }
        utils.setObject(randomBlock, forKeyedSubscript: "randomString" as NSString)
        context.setObject(utils, forKeyedSubscript: "utils" as NSString)

        // 探测阶段不联网，避免跨线程碰 JSContext
        let httpBlock: @convention(block) (String, JSValue, JSValue) -> Void = { _, _, reject in
            reject.call(withArguments: ["probe: network disabled"])
        }
        context.setObject(httpBlock, forKeyedSubscript: "__http" as NSString)

        let md5Block: @convention(block) (String) -> String = { CryptoBridge.md5($0) }
        let sha1Block: @convention(block) (String) -> String = { CryptoBridge.sha1($0) }
        let sha256Block: @convention(block) (String) -> String = { CryptoBridge.sha256($0) }
        let aesBlock: @convention(block) (String, String, String, Int, String, Int) -> String = {
            dataB64, keyB64, ivB64, decrypt, mode, pkcs7 in
            CryptoBridge.aes(dataB64: dataB64, keyB64: keyB64,
                            ivB64: ivB64.isEmpty ? nil : ivB64,
                            decrypt: decrypt != 0, mode: mode, pkcs7: pkcs7 != 0) ?? ""
        }
        context.setObject(md5Block, forKeyedSubscript: "__cryptoMd5" as NSString)
        context.setObject(sha1Block, forKeyedSubscript: "__cryptoSha1" as NSString)
        context.setObject(sha256Block, forKeyedSubscript: "__cryptoSha256" as NSString)
        context.setObject(aesBlock, forKeyedSubscript: "__cryptoAes" as NSString)

        _ = context.evaluateScript(bootstrapJS)
        _ = context.evaluateScript(script)
        guard context.exception == nil else { return fallback }

        guard let moduleValue = context.objectForKeyedSubscript("module"),
              let exported = moduleValue.objectForKeyedSubscript("exports"),
              !exported.isUndefined, !exported.isNull else { return fallback }

        func string(_ key: String) -> String? {
            guard let value = exported.objectForKeyedSubscript(key),
                  !value.isUndefined, !value.isNull else { return nil }
            return value.toString()
        }

        var types = ["music"]
        if let value = exported.objectForKeyedSubscript("supportedSearchType"),
           let array = value.toArray() as? [String], !array.isEmpty {
            types = array
        }

        return (string("name") ?? fallbackName,
                string("platform") ?? "unknown",
                string("version") ?? "1.0.0",
                string("author"),
                string("description"),
                types)
    }

    /// 在线导入：抓下来再走本地导入那一套
    @discardableResult
    func importPlugin(fromRemote urlString: String) async throws -> MFPlugin {
        let temp = try await RemoteSource.download(urlString)
        defer { RemoteSource.cleanup(temp) }
        return try await importPlugin(from: temp)
    }

    func remove(_ id: String) {
        if let item = plugins.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(item.fileName))
        }
        runtimes[id] = nil
        plugins.removeAll { $0.id == id }
        saveIndex()
    }

    func plugin(id: String) -> MFPlugin? { plugins.first { $0.id == id } }

    // MARK: 调用

    /// 一条搜索结果带上它是哪个插件给的，播放时才知道该问谁
    struct MFSearchHit: Identifiable {
        let pluginID: String
        let pluginName: String
        let music: MFMusic
        var id: String { "\(pluginID)#\(music.id)" }
    }

    /// 所有启用的插件一起搜，按「歌名 + 歌手」去重
    func searchAll(keyword: String,
                   page: Int = 1) async -> (hits: [MFSearchHit], failures: [(name: String, message: String)]) {
        let enabled = plugins.filter { $0.enabled }
        guard !enabled.isEmpty else { return ([], []) }

        return await withTaskGroup(of: (MFPlugin, Result<[MFMusic], Error>).self) { group in
            for plugin in enabled {
                group.addTask { [self] in
                    do {
                        let list = try await search(pluginID: plugin.id, keyword: keyword, page: page, type: "music")
                        return (plugin, .success(list))
                    } catch {
                        return (plugin, .failure(error))
                    }
                }
            }

            var hits: [MFSearchHit] = []
            var failures: [(name: String, message: String)] = []
            var seen = Set<String>()

            for await (plugin, result) in group {
                switch result {
                case .success(let list):
                    for music in list {
                        let key = "\(music.title.lowercased())|\(music.artist.lowercased())"
                        guard !seen.contains(key) else { continue }
                        seen.insert(key)
                        hits.append(MFSearchHit(pluginID: plugin.id, pluginName: plugin.name, music: music))
                    }
                case .failure(let error):
                    failures.append((plugin.name, error.localizedDescription))
                }
            }
            return (hits, failures)
        }
    }

    func search(pluginID: String,
                keyword: String,
                page: Int = 1,
                type: String = "music") async throws -> [MFMusic] {
        let runtime = try runtime(for: pluginID)

        let args: [Any] = [keyword, page, type]
        let data = try await call(runtime: runtime, method: "search", args: args)

        guard let dict = data as? [String: Any] else {
            throw MFError.invalidResult("\(data ?? "nil")")
        }
        let list = (dict["data"] as? [[String: Any]]) ?? []
        let platform = plugin(id: pluginID)?.platform ?? ""
        return musicList(from: list, platform: platform)
    }

    /// 把插件返回的音乐数组映射成 MFMusic（搜索和歌单详情共用）
    private func musicList(from list: [[String: Any]], platform: String) -> [MFMusic] {
        list.compactMap { item -> MFMusic? in
            guard let title = item["title"] as? String else { return nil }
            let itemID = (item["id"] as? String) ?? (item["id"].map { "\($0)" } ?? UUID().uuidString)
            let raw = (try? JSONSerialization.data(withJSONObject: item))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return MFMusic(
                id: "\(platform)_\(itemID)",
                title: title,
                artist: (item["artist"] as? String) ?? "",
                album: (item["album"] as? String) ?? "",
                artwork: item["artwork"] as? String,
                duration: (item["duration"] as? NSNumber)?.doubleValue ?? 0,
                platform: platform,
                rawJSON: raw
            )
        }
    }

    // MARK: 我的歌单

    /// 登录用户的歌单。插件签名不统一，先按 (page) 试，不行再按 (session, page)
    func userPlaylists(pluginID: String, page: Int = 1) async throws -> [MFSheet] {
        let runtime = try runtime(for: pluginID)

        // 插件没实现这个方法时，别抛 "is not a function"，直接说人话
        if let exports = exportsValue(runtime),
           exports.objectForKeyedSubscript("getUserPlaylists")?.isUndefined != false {
            throw MFError.invalidResult("这个插件没有实现 getUserPlaylists，读不到账号歌单")
        }

        await restoreSessionIfNeeded(pluginID: pluginID, runtime: runtime)

        let session = MFAccountStore.shared.account(for: pluginID)?.session

        var result: Any?
        do {
            result = try await call(runtime: runtime, method: "getUserPlaylists", args: [page])
            if (result as? [String: Any])?["data"] == nil, let session {
                result = try await call(runtime: runtime, method: "getUserPlaylists", args: [session, page])
            }
        } catch {
            if MFAccountStore.looksLikeExpired(error.localizedDescription) {
                MFAccountStore.shared.markExpired(pluginID)
            }
            guard let session else { throw error }
            result = try await call(runtime: runtime, method: "getUserPlaylists", args: [session, page])
        }

        guard let dict = result as? [String: Any] else { return [] }
        let list = (dict["data"] as? [[String: Any]]) ?? []
        let platform = plugin(id: pluginID)?.platform ?? ""

        return list.compactMap { item -> MFSheet? in
            guard let title = item["title"] as? String else { return nil }
            let sheetID = (item["id"] as? String) ?? (item["id"].map { "\($0)" } ?? UUID().uuidString)
            let raw = (try? JSONSerialization.data(withJSONObject: item))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return MFSheet(id: sheetID,
                           title: title,
                           artist: (item["artist"] as? String) ?? "",
                           artwork: item["artwork"] as? String,
                           worksNum: (item["worksNum"] as? NSNumber)?.intValue ?? 0,
                           rawJSON: raw)
        }
    }

    /// 歌单里的歌
    func sheetMusic(pluginID: String, sheetJSON: String, page: Int = 1) async throws -> [MFMusic] {
        let runtime = try runtime(for: pluginID)
        guard let data = sheetJSON.data(using: .utf8),
              let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }

        let result = try await call(runtime: runtime, method: "getMusicSheetInfo", args: [item, page])
        guard let dict = result as? [String: Any] else { return [] }

        let list = (dict["musicList"] as? [[String: Any]])
            ?? (dict["data"] as? [[String: Any]])
            ?? []
        let platform = plugin(id: pluginID)?.platform ?? ""
        return musicList(from: list, platform: platform)
    }

    /// 冷启动后把会话喂回插件（有些插件靠 pollLoginStatus 恢复内部状态）
    private func restoreSessionIfNeeded(pluginID: String, runtime: Runtime) async {
        guard !restoredPlugins.contains(pluginID) else { return }
        restoredPlugins.insert(pluginID)

        guard let session = MFAccountStore.shared.account(for: pluginID)?.session, !session.isEmpty else {
            return
        }
        _ = try? await call(runtime: runtime, method: "pollLoginStatus", args: [session])
    }

    func mediaSource(pluginID: String,
                     music: MFMusic,
                     quality: String? = nil) async throws -> MFMediaSource {
        let resolvedQuality = quality ?? PlaybackSettings.shared.quality.musicFreeCode
        let runtime = try runtime(for: pluginID)

        guard let data = music.rawJSON.data(using: .utf8),
              let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MFError.invalidResult("musicItem 反序列化失败")
        }

        let result = try await call(runtime: runtime, method: "getMediaSource", args: [item, resolvedQuality])

        var urlString: String?
        var headers: [String: String] = [:]

        if let dict = result as? [String: Any] {
            urlString = dict["url"] as? String
            if let h = dict["headers"] as? [String: Any] {
                for (k, v) in h { headers[k] = "\(v)" }
            }
        } else if let text = result as? String {
            urlString = text
        }

        guard let raw = urlString, let url = URL(string: raw) else {
            throw MFError.invalidResult("\(result ?? "nil")")
        }
        return MFMediaSource(url: url, headers: headers)
    }

    /// 可选：拿歌词原文（LRC）
    /// 拉歌词：主歌词 + 翻译（能拿到翻译就一起返回）
    func lyric(pluginID: String, music: MFMusic) async throws -> MFLyric? {
        let runtime = try runtime(for: pluginID)

        guard let data = music.rawJSON.data(using: .utf8),
              let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let result = try await call(runtime: runtime, method: "getLyric", args: [item])
        return Self.parseLyricResult(result)
    }

    /// 插件返回的形状有好几种，这里统一成 MFLyric
    static func parseLyricResult(_ result: Any?) -> MFLyric? {
        if let text = result as? String {
            return text.isEmpty ? nil : MFLyric(main: text, translation: nil)
        }
        guard let dict = result as? [String: Any] else { return nil }

        var main = (dict["rawLrc"] as? String) ?? (dict["lrc"] as? String)
        var translation = (dict["tlyric"] as? String) ?? (dict["tlrc"] as? String)

        if main == nil, let inner = dict["lyric"] as? [String: Any] {
            main = (inner["lrc"] as? String) ?? (inner["lyric"] as? String)
            translation = translation ?? (inner["tlrc"] as? String)
        }

        guard let mainText = main, !mainText.isEmpty else { return nil }
        let cleanTranslation = (translation?.isEmpty == false) ? translation : nil
        return MFLyric(main: mainText, translation: cleanTranslation)
    }

    // MARK: 账号

    /// cookie 之类需要用户填的变量
    func userVariables(pluginID: String) -> [MFUserVariable] {
        guard let runtime = try? runtime(for: pluginID),
              let exports = exportsValue(runtime) else { return [] }

        guard let array = exports.objectForKeyedSubscript("userVariables")?.toArray() as? [[String: Any]] else {
            return []
        }
        return array.compactMap { item in
            guard let key = item["key"] as? String else { return nil }
            return MFUserVariable(key: key,
                                  name: (item["name"] as? String) ?? key,
                                  hint: (item["hint"] as? String) ?? "")
        }
    }

    func loginMethods(pluginID: String) -> [MFLoginMethod] {
        guard let runtime = try? runtime(for: pluginID),
              let exports = exportsValue(runtime) else { return [] }

        guard let array = exports.objectForKeyedSubscript("loginMethods")?.toArray() as? [[String: Any]] else {
            return []
        }
        return array.compactMap { item in
            guard let key = item["key"] as? String else { return nil }
            return MFLoginMethod(key: key, name: (item["name"] as? String) ?? key)
        }
    }

    /// 拿登录会话（一般是二维码）
    func loginSession(pluginID: String) async throws -> MFLoginSession {
        let runtime = try runtime(for: pluginID)
        let result = try await call(runtime: runtime, method: "getLoginSession", args: [])

        guard let dict = result as? [String: Any] else {
            throw MFError.invalidResult("登录会话为空")
        }
        let session = (dict["session"] as? String) ?? ""
        guard !session.isEmpty else {
            throw MFError.jsError((dict["hint"] as? String) ?? "插件没有返回登录会话")
        }
        return MFLoginSession(session: session,
                              qrText: dict["qrText"] as? String,
                              expiresIn: (dict["expiresIn"] as? NSNumber)?.doubleValue ?? 180,
                              hint: dict["hint"] as? String)
    }

    /// 轮询扫码结果
    func pollLogin(_ pluginID: String, session: String) async throws -> (status: String, session: String?, info: MFAccountInfo?) {
        let runtime = try runtime(for: pluginID)

        // 两种调用形态都试：有的插件收裸字符串，有的收 { session }
        var dict = try? await call(runtime: runtime, method: "pollLoginStatus", args: [session]) as? [String: Any]
        if dict == nil {
            dict = try? await call(runtime: runtime, method: "pollLoginStatus", args: [["session": session]]) as? [String: Any]
        }
        guard let dict else { return ("waiting", nil, nil) }

        let status = Self.normalizeLoginStatus(dict)
        let newSession = dict["session"] as? String

        var info: MFAccountInfo?
        if let account = dict["accountInfo"] as? [String: Any] {
            info = MFAccountInfo(nickname: (account["nickname"] as? String) ?? (account["userName"] as? String),
                                 avatar: account["avatar"] as? String,
                                 vip: (account["vipType"] as? Int ?? 0) > 0,
                                 raw: Self.prettyJSON(account) ?? "{}")
        }
        return (status, newSession, info)
    }

    /// 把各家插件的状态值统一成 success / failed / waiting / 原始值
    private static func normalizeLoginStatus(_ dict: [String: Any]) -> String {
        // 给了账号信息：肯定是登录成功
        if dict["accountInfo"] != nil || dict["account"] != nil { return "success" }

        let value = dict["status"] ?? dict["state"] ?? dict["code"] ?? dict["result"]
        let text: String
        if let string = value as? String {
            text = string.trimmingCharacters(in: .whitespaces).lowercased()
        } else if let number = value as? NSNumber {
            text = "code=\(number.intValue)"
        } else {
            return "waiting"
        }

        let successWords = ["success", "ok", "logged", "logined", "confirm", "confirmed", "done", "已确认", "成功"]
        if successWords.contains(where: { text.contains($0) }) { return "success" }

        let failWords = ["fail", "expired", "cancel", "error", "拒绝", "失效"]
        if failWords.contains(where: { text.contains($0) }) { return "failed" }

        return text
    }

    func accountInfo(pluginID: String) async -> MFAccountInfo? {
        await accountInfoDetailed(pluginID: pluginID).info
    }

    /// 主动校验登录态：能给账号信息就是没掉线
    @discardableResult
    func verifyAccount(pluginID: String) async -> Bool {
        guard MFAccountStore.shared.isLoggedIn(pluginID) else { return false }

        let result = await accountInfoDetailed(pluginID: pluginID)
        if result.info != nil {
            MFAccountStore.shared.registerVerificationSuccess(pluginID)
            return true
        }

        // 探不到不立刻判死：要连续两次、且登录已超过 60 秒
        let marked = MFAccountStore.shared.registerVerificationFailure(pluginID, message: result.error)
        return !marked
    }

    /// 扫码拿到的 session 其实是 Cookie 串；插件要求把它放进 userVariables 里对应的键
    func sessionCookieKey(pluginID: String) -> String? {
        let vars = userVariables(pluginID: pluginID)
        let platform = (plugin(id: pluginID)?.platform ?? "").lowercased()
        if !platform.isEmpty,
           let exact = vars.first(where: { $0.key.lowercased() == platform + "cookie" }) {
            return exact.key
        }
        return vars.first { $0.key.lowercased().contains("cookie") }?.key
    }

    /// 扫码后探一下就绪状态：不依赖本地是否已存会话
    /// （verifyAccount 会先检查 isLoggedIn，扫码过程中恒为 false，用它永远探不到）
    func probeAccount(pluginID: String) async -> MFAccountInfo? {
        await accountInfoDetailed(pluginID: pluginID).info
    }

    func accountInfoDetailed(pluginID: String) async -> (info: MFAccountInfo?, error: String?) {
        guard let runtime = try? runtime(for: pluginID) else {
            return (nil, "runtime 不可用")
        }
        do {
            let result = try await call(runtime: runtime, method: "getAccountInfo", args: [])
            guard let dict = result as? [String: Any] else {
                return (nil, "插件返回空账号信息")
            }

            // 插件用 status 表示登录态：unauthenticated / fail 时不算拿到账号
            let state = (dict["status"] as? String)?.lowercased()
                ?? (dict["state"] as? String)?.lowercased() ?? ""
            if state.contains("unauthenticated") || state == "fail" || state == "failed" {
                return (nil, (dict["message"] as? String) ?? "未登录")
            }

            // 各插件包装不同：有的直接给 nickname，有的塞在 data / profile / account 里
            var body = dict
            for key in ["data", "profile", "account", "user"] {
                if let nested = dict[key] as? [String: Any] {
                    body = nested
                    break
                }
            }

            let nickname = (body["nickname"] as? String)
                ?? (body["userName"] as? String)
                ?? (body["name"] as? String)
                ?? (dict["nickname"] as? String)
                ?? (dict["userName"] as? String)
            let avatar = (body["avatar"] as? String) ?? (dict["avatar"] as? String)

            guard nickname != nil || avatar != nil else {
                return (nil, "插件没有返回账号信息")
            }

            let info = MFAccountInfo(nickname: nickname,
                                     avatar: avatar,
                                     vip: (body["vipType"] as? Int ?? 0) > 0,
                                     raw: Self.prettyJSON(dict) ?? "{}")
            return (info, nil)
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    /// 账号信息变了要重建 runtime，才能带上新的 userVariables
    func invalidateRuntime(_ pluginID: String) {
        runtimes[pluginID] = nil
        restoredPlugins.remove(pluginID)
    }

    private func exportsValue(_ runtime: Runtime) -> JSValue? {
        runtime.context.objectForKeyedSubscript("module")?.objectForKeyedSubscript("exports")
    }

    private static func prettyJSON(_ object: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// 有些插件只给逐字数组（getWordByWordLyric），转成增强 LRC 复用现有解析
    func wordByWordLyric(pluginID: String, music: MFMusic) async throws -> String? {
        let runtime = try runtime(for: pluginID)
        guard let data = music.rawJSON.data(using: .utf8),
              let item = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let result = try await call(runtime: runtime, method: "getWordByWordLyric", args: [item])
        return WordLyricConverter.enhancedLRC(from: result)
    }

    // MARK: 运行时

    private func runtime(for pluginID: String) throws -> Runtime {
        if let runtime = runtimes[pluginID], runtime.methods != nil { return runtime }

        guard let plugin = plugin(id: pluginID) else { throw MFError.noExports }
        let file = folder.appendingPathComponent(plugin.fileName)
        guard let script = try? String(contentsOf: file, encoding: .utf8) else {
            throw MFError.fileUnreadable
        }
        let runtime = try makeRuntime(script: script,
                                      variables: MFAccountStore.shared.variables(for: pluginID))
        runtimes[pluginID] = runtime
        return runtime
    }

    private func makeRuntime(script: String, variables: [String: String] = [:]) throws -> Runtime {
        guard let context = JSContext() else { throw MFError.compileFailed("JSContext 创建失败") }
        let runtime = Runtime(context: context)

        context.exceptionHandler = { _, exception in
            print("[MF] exception:", exception?.toString() ?? "unknown")
        }

        // console
        let console = JSValue(newObjectIn: context)
        let logBlock: @convention(block) (JSValue) -> Void = { v in print("[MF]", v.toString() ?? "") }
        for key in ["log", "info", "warn", "error"] {
            console?.setObject(logBlock, forKeyedSubscript: key as NSString)
        }
        context.setObject(console, forKeyedSubscript: "console" as NSString)

        // module / exports
        let exports = JSValue(newObjectIn: context)!
        let module = JSValue(newObjectIn: context)!
        module.setObject(exports, forKeyedSubscript: "exports" as NSString)
        context.setObject(module, forKeyedSubscript: "module" as NSString)
        context.setObject(exports, forKeyedSubscript: "exports" as NSString)

        // env / utils
        let env = JSValue(newObjectIn: context)!
        let variableObject = JSValue(newObjectIn: context)!
        for (key, value) in variables {
            variableObject.setObject(value, forKeyedSubscript: key as NSString)
        }
        env.setObject(variableObject, forKeyedSubscript: "userVariables" as NSString)
        context.setObject(env, forKeyedSubscript: "env" as NSString)

        let utils = JSValue(newObjectIn: context)!
        let randomBlock: @convention(block) (Int) -> String = { n in
            String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(max(1, n)))
        }
        utils.setObject(randomBlock, forKeyedSubscript: "randomString" as NSString)
        context.setObject(utils, forKeyedSubscript: "utils" as NSString)

        // __http：真实网络出口
        let httpBlock: @convention(block) (String, JSValue, JSValue) -> Void = { [weak context] configJSON, resolve, reject in
            guard let context else { return }
            guard let data = configJSON.data(using: .utf8),
                  let cfg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let urlString = cfg["url"] as? String,
                  let url = URL(string: urlString) else {
                reject.call(withArguments: ["bad config"])
                return
            }

            var request = URLRequest(url: url)
            request.timeoutInterval = min(30, (cfg["timeout"] as? NSNumber)?.doubleValue ?? 15)
            request.httpMethod = (cfg["method"] as? String) ?? "GET"

            if let headers = cfg["headers"] as? [String: Any] {
                for (key, value) in headers { request.setValue("\(value)", forHTTPHeaderField: key) }
            }
            if let body = cfg["body"] as? String {
                request.httpBody = body.data(using: .utf8)
            }

            URLSession.shared.dataTask(with: request) { data, response, error in
                DispatchQueue.main.async {
                    if let error {
                        reject.call(withArguments: [error.localizedDescription])
                        return
                    }
                    let http = response as? HTTPURLResponse
                    let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""

                    var payload: [String: Any] = [
                        "status": http?.statusCode ?? 0,
                        "statusText": HTTPURLResponse.localizedString(forStatusCode: http?.statusCode ?? 0),
                        "data": text
                    ]
                    // 能当 JSON 解就交出对象，插件里 axios 默认就期待已解析
                    if let data, let object = try? JSONSerialization.jsonObject(with: data) {
                        payload["data"] = object
                    }
                    var headers: [String: String] = [:]
                    if let http {
                        for (k, v) in http.allHeaderFields { headers["\(k)"] = "\(v)" }
                    }
                    payload["headers"] = headers

                    let json = (try? JSONSerialization.data(withJSONObject: payload))
                        .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                    resolve.call(withArguments: [json])
                }
            }.resume()
        }
        // 加密桥（CommonCrypto），给 JS 侧的 crypto-js 垫片用
        let md5Block: @convention(block) (String) -> String = { CryptoBridge.md5($0) }
        let sha1Block: @convention(block) (String) -> String = { CryptoBridge.sha1($0) }
        let sha256Block: @convention(block) (String) -> String = { CryptoBridge.sha256($0) }
        let aesBlock: @convention(block) (String, String, String, Int, String, Int) -> String = {
            dataB64, keyB64, ivB64, decrypt, mode, pkcs7 in
            CryptoBridge.aes(dataB64: dataB64,
                            keyB64: keyB64,
                            ivB64: ivB64.isEmpty ? nil : ivB64,
                            decrypt: decrypt != 0,
                            mode: mode,
                            pkcs7: pkcs7 != 0) ?? ""
        }
        context.setObject(md5Block, forKeyedSubscript: "__cryptoMd5" as NSString)
        context.setObject(sha1Block, forKeyedSubscript: "__cryptoSha1" as NSString)
        context.setObject(sha256Block, forKeyedSubscript: "__cryptoSha256" as NSString)
        context.setObject(aesBlock, forKeyedSubscript: "__cryptoAes" as NSString)

        context.setObject(httpBlock, forKeyedSubscript: "__http" as NSString)

        // 迷你 axios + require（在 JS 里实现，方便直接 throw）
        _ = context.evaluateScript(Self.bootstrapJS)

        // 执行插件
        _ = context.evaluateScript(script)
        if let exception = context.exception {
            throw MFError.compileFailed(exception.toString() ?? "unknown")
        }

        guard let moduleValue = context.objectForKeyedSubscript("module"),
              let exportsValue = moduleValue.objectForKeyedSubscript("exports"),
              !exportsValue.isUndefined, !exportsValue.isNull else {
            throw MFError.noExports
        }

        let methodsValue = exportsValue.objectForKeyedSubscript("methods")
        let methods = (methodsValue?.isObject == true && methodsValue?.isUndefined == false)
            ? methodsValue
            : exportsValue

        guard let methods, methods.isObject else { throw MFError.noExports }

        context.setObject(methods, forKeyedSubscript: "__mfMethods" as NSString)
        runtime.methods = methods
        return runtime
    }

    // MARK: 调用桥

    private func call(runtime: Runtime, method: String, args: [Any]) async throws -> Any? {
        guard let methods = runtime.methods else { throw MFError.noExports }
        guard let fn = methods.objectForKeyedSubscript(method),
              !fn.isUndefined, !fn.isNull, fn.isObject else {
            throw MFError.methodMissing(method)
        }

        guard let argData = try? JSONSerialization.data(withJSONObject: args),
              let argJSON = String(data: argData, encoding: .utf8) else {
            throw MFError.invalidResult("参数序列化失败")
        }

        return try await withCheckedThrowingContinuation { continuation in
            let context = runtime.context
            let once = OnceFlag()

            let bridge: @convention(block) (String) -> Void = { resultJSON in
                guard once.tryClaim() else { return }
                guard let data = resultJSON.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continuation.resume(throwing: MFError.invalidResult(resultJSON))
                    return
                }
                if let ok = obj["ok"] as? Bool, ok {
                    continuation.resume(returning: obj["data"])
                } else {
                    continuation.resume(throwing: MFError.jsError(obj["error"] as? String ?? "unknown"))
                }
            }
            context.setObject(bridge, forKeyedSubscript: "__mfCallback" as NSString)

            let literal = Self.jsLiteral(argJSON)
            _ = context.evaluateScript("globalThis.__mfDispatch(\(Self.jsLiteral(method)), \(literal));")

            DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
                guard once.tryClaim() else { return }
                continuation.resume(throwing: MFError.jsError("超时（25 秒）"))
            }
        }
    }

    // MARK: 索引

    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    private func saveIndex() {
        guard let data = try? JSONEncoder().encode(plugins) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([MFPlugin].self, from: data) else { return }
        plugins = saved.filter {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent($0.fileName).path)
        }
    }

    private static func jsLiteral(_ text: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [text]),
              let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        return String(json.dropFirst().dropLast())
    }

    // MARK: JS 引导代码

    private static let bootstrapJS = """
    (function () {
      function doRequest(config) {
        return new Promise(function (resolve, reject) {
          try {
            var cfg = {
              url: config.url,
              method: (config.method || 'GET').toUpperCase(),
              headers: config.headers || {},
              body: null,
              timeout: config.timeout || 15000
            };
            var data = config.data;
            if (data !== undefined && data !== null) {
              cfg.body = typeof data === 'string' ? data : JSON.stringify(data);
            }
            var params = config.params;
            if (params && typeof params === 'object') {
              var parts = [];
              for (var k in params) {
                if (params[k] === undefined || params[k] === null) continue;
                parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(params[k]));
              }
              if (parts.length) cfg.url += (cfg.url.indexOf('?') >= 0 ? '&' : '?') + parts.join('&');
            }
            __http(JSON.stringify(cfg), function (resJSON) {
              var res = JSON.parse(resJSON);
              var out = {
                data: res.data,
                status: res.status,
                statusText: res.statusText || '',
                headers: res.headers || {},
                config: config
              };
              if (res.status >= 200 && res.status < 300) {
                resolve(out);
              } else {
                var err = new Error('Request failed with status code ' + res.status);
                err.response = out;
                err.config = config;
                reject(err);
              }
            }, function (msg) { reject(new Error(msg)); });
          } catch (e) { reject(e); }
        });
      }

      function makeAxios() {
        var axios = function (config) { return doRequest(config); };
        axios.request = doRequest;
        axios.get = function (url, cfg) {
          return doRequest(Object.assign({}, cfg || {}, { url: url, method: 'GET' }));
        };
        axios.post = function (url, data, cfg) {
          return doRequest(Object.assign({}, cfg || {}, { url: url, method: 'POST', data: data }));
        };
        axios.put = function (url, data, cfg) {
          return doRequest(Object.assign({}, cfg || {}, { url: url, method: 'PUT', data: data }));
        };
        axios.create = function () { return makeAxios(); };
        axios.defaults = {};
        axios.interceptors = {
          request: { use: function () { return 0; }, eject: function () {} },
          response: { use: function () { return 0; }, eject: function () {} }
        };
        axios.isAxiosError = function (e) { return !!(e && e.response); };
        axios.all = function (list) { return Promise.all(list); };
        axios.spread = function (fn) { return function (arr) { return fn.apply(null, arr); }; };
        return axios;
      }

      globalThis.__axios = makeAxios();

      // ---------- crypto-js 垫片 ----------
      function utf8ToB64(str) { return btoa(unescape(encodeURIComponent(String(str)))); }
      function b64ToUtf8(str) { return decodeURIComponent(escape(atob(String(str)))); }
      function b64ToHex(b64) {
        var bin = atob(b64), hex = '';
        for (var i = 0; i < bin.length; i++) { hex += ('0' + bin.charCodeAt(i).toString(16)).slice(-2); }
        return hex;
      }
      function hexToB64(hex) {
        var bin = '';
        for (var i = 0; i < hex.length; i += 2) { bin += String.fromCharCode(parseInt(hex.substr(i, 2), 16)); }
        return btoa(bin);
      }
      function toB64(value) {
        if (value === null || value === undefined) return '';
        if (typeof value === 'string') return utf8ToB64(value);
        if (value.__b64 !== undefined) return value.__b64;
        if (value.hex !== undefined) return hexToB64(value.hex);
        return utf8ToB64(String(value));
      }

      var CryptoJS = {};
      CryptoJS.enc = {
        Utf8: {
          parse: function (s) { return { __b64: utf8ToB64(s) }; },
          stringify: function (w) { return b64ToUtf8(w.__b64 || ''); }
        },
        Hex: {
          parse: function (s) { return { __b64: hexToB64(s), hex: s }; },
          stringify: function (w) { return w.hex !== undefined ? w.hex : b64ToHex(w.__b64 || ''); }
        },
        Base64: {
          parse: function (s) { return { __b64: s }; },
          stringify: function (w) { return w.__b64 || ''; }
        }
      };
      CryptoJS.mode = { CBC: { mode: 'cbc' }, ECB: { mode: 'ecb' } };
      CryptoJS.pad = { Pkcs7: { pkcs7: 1 }, NoPadding: { pkcs7: 0 } };

      function makeWordArray(hex) {
        return {
          hex: hex,
          __b64: hexToB64(hex),
          toString: function (enc) {
            if (enc && enc === CryptoJS.enc.Base64) return hexToB64(hex);
            return hex;
          }
        };
      }

      CryptoJS.MD5 = function (s) { return makeWordArray(__cryptoMd5(String(s))); };
      CryptoJS.SHA1 = function (s) { return makeWordArray(__cryptoSha1(String(s))); };
      CryptoJS.SHA256 = function (s) { return makeWordArray(__cryptoSha256(String(s))); };

      CryptoJS.AES = {
        encrypt: function (message, key, cfg) {
          var dataB64 = typeof message === 'string' ? utf8ToB64(message) : toB64(message);
          var out = __cryptoAes(
            dataB64,
            toB64(key),
            cfg && cfg.iv ? toB64(cfg.iv) : '',
            0,
            (cfg && cfg.mode && cfg.mode.mode) || 'cbc',
            (cfg && cfg.pad && cfg.pad.pkcs7 === 0) ? 0 : 1
          );
          if (!out) throw new Error('AES encrypt failed');
          return {
            __b64: out,
            ciphertext: { __b64: out, toString: function () { return out; } },
            toString: function (enc) {
              if (enc && enc === CryptoJS.enc.Hex) return b64ToHex(out);
              return out;
            }
          };
        },
        decrypt: function (cipher, key, cfg) {
          var cipherB64 = typeof cipher === 'string' ? cipher : toB64(cipher);
          var out = __cryptoAes(
            cipherB64,
            toB64(key),
            cfg && cfg.iv ? toB64(cfg.iv) : '',
            1,
            (cfg && cfg.mode && cfg.mode.mode) || 'cbc',
            (cfg && cfg.pad && cfg.pad.pkcs7 === 0) ? 0 : 1
          );
          if (!out) throw new Error('AES decrypt failed');
          return {
            __b64: out,
            toString: function (enc) {
              if (enc === CryptoJS.enc.Utf8) return b64ToUtf8(out);
              if (enc === CryptoJS.enc.Hex) return b64ToHex(out);
              return b64ToUtf8(out);
            }
          };
        }
      };

      // ---------- qs 垫片 ----------
      var qsShim = {
        stringify: function (obj, opts) {
          var parts = [];
          var walk = function (prefix, value) {
            if (value === null || value === undefined) return;
            if (Array.isArray(value)) {
              value.forEach(function (v, i) { walk(prefix + '[' + i + ']', v); });
            } else if (typeof value === 'object') {
              Object.keys(value).forEach(function (k) {
                walk(prefix ? prefix + '[' + k + ']' : k, value[k]);
              });
            } else {
              parts.push(prefix + '=' + encodeURIComponent(value));
            }
          };
          Object.keys(obj || {}).forEach(function (k) { walk(k, obj[k]); });
          return parts.join((opts && opts.delimiter) || '&');
        },
        parse: function (str) {
          var out = {};
          String(str || '').split('&').forEach(function (pair) {
            if (!pair) return;
            var i = pair.indexOf('=');
            var k = decodeURIComponent(i < 0 ? pair : pair.slice(0, i));
            var v = i < 0 ? '' : decodeURIComponent(pair.slice(i + 1));
            out[k] = v;
          });
          return out;
        }
      };

      var __modules = {
        axios: globalThis.__axios,
        'crypto-js': CryptoJS,
        cryptoJs: CryptoJS,
        qs: qsShim
      };

      globalThis.require = function (name) {
        var m = __modules[name];
        if (m === undefined) throw new Error('MODULE_NOT_FOUND: ' + name);
        return m;
      };

      globalThis.__mfDispatch = function (fnName, argsJSON) {
        var cb = globalThis.__mfCallback;
        var fail = function (e) {
          cb(JSON.stringify({ ok: false, error: String((e && e.message) || e) }));
        };
        try {
          var m = globalThis.__mfMethods;
          var fn = m && m[fnName];
          if (typeof fn !== 'function') throw new Error('method not found: ' + fnName);
          var args = JSON.parse(argsJSON || '[]');
          Promise.resolve(fn.apply(m, args)).then(function (value) {
            cb(JSON.stringify({ ok: true, data: value === undefined ? null : value }));
          }).catch(fail);
        } catch (e) { fail(e); }
      };
    })();
    """
}
