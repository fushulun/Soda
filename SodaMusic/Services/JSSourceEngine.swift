//
//  JSSourceEngine.swift
//  第三方 JS 音源（洛雪 LX 那套自定义源协议）
//
//  原理：JavaScriptCore 里造一个 lx 运行时 →
//    1. 脚本执行时拿到 globalThis.lx
//    2. 用 lx.on(lx.EVENT_NAMES.request, fn) 注册请求处理器
//    3. App 要放歌时，把 { source, action:'musicUrl', info } 丢进去，拿回直链
//  lx.request 走 URLSession，lx.utils.buffer 用 Base64 顶。
//

import Foundation
import JavaScriptCore
import Combine

// MARK: - 元信息

/// 音源自己上报的能力（来自 send(inited) 的 sources 字段）
struct SourceCapability: Identifiable, Codable, Equatable {
    var id: String          // 平台 key：kw / wy / kg / tx / mg
    var name: String        // 酷我音乐
    var actions: [String]   // ["musicUrl"]
    var qualities: [String] // ["128k","320k","flac"]
}

struct LXMusic: Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let artwork: String?
    let platformKey: String
    let rawJSON: String
}

struct JSSource: Identifiable, Codable, Equatable {
    var id: String              // UUID
    var name: String
    var author: String
    var version: String
    var desc: String
    var fileName: String        // Documents/SodaSources/<id>.js
    var enabled: Bool = true
    /// 脚本 send(inited) 上报的平台能力，导入时抓一次
    var capabilities: [SourceCapability]? = nil
}

enum JSSourceError: LocalizedError {
    case fileUnreadable
    case compileFailed(String)
    case notRegistered
    case jsError(String)
    case invalidResult(String)
    case noActiveSource

    var errorDescription: String? {
        switch self {
        case .fileUnreadable:        return "文件读不出来（可能是编码不是 UTF-8）"
        case .compileFailed(let s):  return "脚本执行失败：\(s)"
        case .notRegistered:         return "这个源没有注册 request 处理器"
        case .jsError(let s):        return "音源报错：\(s)"
        case .invalidResult(let s):  return "音源返回了无法使用的结果：\(s)"
        case .noActiveSource:        return "没有启用任何音源"
        }
    }
}

// MARK: - 引擎

@MainActor
final class JSSourceEngine: ObservableObject {

    static let shared = JSSourceEngine()

    @Published private(set) var sources: [JSSource] = []
    @Published var activeSourceID: String? {
        didSet { UserDefaults.standard.set(activeSourceID, forKey: "soda.activeJSSource") }
    }

    /// 每个源一个独立 JSContext，避免全局变量互相污染
    private var runtimes: [String: Runtime] = [:]

    /// 防止 JS 回调多次触发导致 resume 两次崩溃
    private final class OnceFlag {
        private var done = false
        func tryClaim() -> Bool {
            if done { return false }
            done = true
            return true
        }
    }

    private final class Runtime {
        let context: JSContext
        let timers: JSCTimerHub
        var handler: JSValue?
        var meta: JSSource?
        var capabilities: [SourceCapability] = []

        init(context: JSContext) {
            self.context = context
            // JSCore 没有 setTimeout，音源脚本的超时竞速全靠它
            self.timers = JSCTimerHub(context: context)
            self.timers.install()
        }
    }

    /// 用来在 send 回调里同步收集能力清单
    private final class CapsBox {
        var items: [SourceCapability] = []
    }

    private let folder: URL

    private init() {
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SodaSources", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        loadIndex()
        activeSourceID = UserDefaults.standard.string(forKey: "soda.activeJSSource")
    }

    // MARK: 列表

    var activeSource: JSSource? {
        guard let id = activeSourceID else { return nil }
        return sources.first { $0.id == id && $0.enabled }
    }

    func source(id: String) -> JSSource? {
        sources.first { $0.id == id }
    }

    // MARK: 导入 / 删除 / 启停

    @discardableResult
    func importSource(from url: URL) throws -> JSSource {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { throw JSSourceError.fileUnreadable }
        guard let text = String(data: data, encoding: .utf8) else {
            throw JSSourceError.fileUnreadable
        }

        let id = UUID().uuidString
        let fileName = "\(id).js"
        try data.write(to: folder.appendingPathComponent(fileName), options: .atomic)

        // 先读元信息，再跑一遍（脚本启动就可能读 currentScriptInfo）
        let parsed = parseMeta(text)
        let runtime = try makeRuntime(script: text,
                                      scriptName: parsed.name,
                                      scriptVersion: parsed.version,
                                      scriptAuthor: parsed.author,
                                      scriptDesc: parsed.desc)
        var source = JSSource(
            id: id,
            name: parsed.name.isEmpty ? url.deletingPathExtension().lastPathComponent : parsed.name,
            author: parsed.author,
            version: parsed.version,
            desc: parsed.desc,
            fileName: fileName
        )

        runtime.meta = source
        source.capabilities = runtime.capabilities
        runtimes[id] = runtime
        sources.append(source)
        if activeSourceID == nil { activeSourceID = id }
        saveIndex()
        return source
    }

    /// 在线导入：抓下来再走本地导入那一套
    @discardableResult
    func importSource(fromRemote urlString: String) async throws -> JSSource {
        let temp = try await RemoteSource.download(urlString)
        defer { RemoteSource.cleanup(temp) }
        return try importSource(from: temp)
    }

    /// 内置示例音源（打进 App 包的那份）
    @discardableResult
    func installDemoSource() throws -> JSSource {
        guard let bundled = Bundle.main.url(forResource: "demo-source", withExtension: "js") else {
            throw JSSourceError.fileUnreadable
        }
        if sources.contains(where: { $0.name.contains("示例") || $0.name.contains("demo") }) {
            if let existing = sources.first(where: { $0.name.contains("示例") || $0.name.contains("demo") }) {
                return existing
            }
        }
        return try importSource(from: bundled)
    }

    var hasDemoSource: Bool {
        sources.contains { $0.name.contains("示例") || $0.name.lowercased().contains("demo") }
    }

    func remove(_ id: String) {
        if let item = sources.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(item.fileName))
        }
        runtimes[id] = nil
        sources.removeAll { $0.id == id }
        if activeSourceID == id {
            activeSourceID = sources.first(where: { $0.enabled })?.id
        }
        saveIndex()
    }

    func setEnabled(_ id: String, _ enabled: Bool) {
        guard let index = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[index].enabled = enabled
        if !enabled, activeSourceID == id {
            activeSourceID = sources.first(where: { $0.enabled && $0.id != id })?.id
        }
        saveIndex()
    }

    func setActive(_ id: String) {
        activeSourceID = id
    }

    // MARK: 解析播放直链

    /// 拿一首歌去问音源要 URL
    func resolveMusicURL(song: Song, quality: String = "320k") async throws -> URL {
        let sourceID = song.jsSourceID ?? activeSourceID
        guard let id = sourceID, let source = source(id: id), source.enabled else {
            throw JSSourceError.noActiveSource
        }

        let musicInfo = musicInfo(of: song)

        // 没有明确平台时，从脚本声明的能力里挑第一个支持 musicUrl 的平台，
        // 以前这里默认塞 "local"，脚本会报「未知音源或没有可用后端: local」
        let key = song.jsSourceKey
            ?? source.capabilities?.first(where: { $0.actions.contains("musicUrl") })?.id
        guard let key else {
            throw JSSourceError.invalidResult("这个音源没有声明 musicUrl 平台")
        }

        let urlString = try await callMusicURL(sourceID: id,
                                               sourceKey: key,
                                               quality: quality,
                                               musicInfo: musicInfo)

        guard let url = URL(string: urlString) else {
            throw JSSourceError.invalidResult(urlString)
        }
        return url
    }

    private func musicInfo(of song: Song) -> [String: Any] {
        song.jsMusicInfo.flatMap { json -> [String: Any]? in
            guard let data = json.data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            return dict
        } ?? ["name": song.title, "singer": song.artist, "songmid": song.id]
    }

    /// 多源自动降级：按「指定源 → 其余启用的源」顺序试，第一个出链就返回
    func resolveMusicURLWithFallback(song: Song,
                                     quality: String = "320k") async throws -> (url: URL, sourceID: String) {
        var candidates: [JSSource] = []
        if let explicit = song.jsSourceID, let match = source(id: explicit), match.enabled {
            candidates.append(match)
        }
        for item in sources where item.enabled && !candidates.contains(where: { $0.id == item.id }) {
            candidates.append(item)
        }

        var errors: [String] = []
        let info = musicInfo(of: song)

        for candidate in candidates {
            guard let caps = candidate.capabilities,
                  !caps.filter({ $0.actions.contains("musicUrl") }).isEmpty else { continue }

            let key: String
            if let wanted = song.jsSourceKey, caps.contains(where: { $0.id == wanted && $0.actions.contains("musicUrl") }) {
                key = wanted
            } else {
                key = caps.first(where: { $0.actions.contains("musicUrl") })?.id ?? "local"
            }

            do {
                let urlString = try await callMusicURL(sourceID: candidate.id,
                                                       sourceKey: key,
                                                       quality: quality,
                                                       musicInfo: info)
                if let url = URL(string: urlString) {
                    if candidates.count > 1, candidate.id != song.jsSourceID {
                        print("[LX] 降级到 \(candidate.name)/\(key)")
                    }
                    return (url, candidate.id)
                }
            } catch {
                errors.append("\(candidate.name): \(error.localizedDescription)")
            }
        }

        throw JSSourceError.invalidResult(errors.isEmpty ? "没有可用的音源" : errors.joined(separator: "\n"))
    }

    // MARK: lyric / pic / search

    private func supports(_ source: JSSource, action: String) -> Bool {
        guard let caps = source.capabilities else { return false }
        return caps.contains { $0.actions.contains(action) }
    }

    func callAction(sourceID: String,
                    sourceKey: String,
                    action: String,
                    info: [String: Any]) async throws -> Any? {
        guard let source = source(id: sourceID), source.enabled else { throw JSSourceError.noActiveSource }
        guard supports(source, action: action) else {
            throw JSSourceError.invalidResult("音源没有声明 \(action) action")
        }
        let runtime = try runtime(for: source)
        guard runtime.handler != nil else { throw JSSourceError.notRegistered }
        return try await dispatch(runtime: runtime, sourceKey: sourceKey, action: action, info: info)
    }

    func resolveLyric(song: Song, sourceID: String? = nil) async throws -> String? {
        guard let id = sourceID ?? song.jsSourceID ?? activeSourceID, let source = source(id: id) else { return nil }
        guard supports(source, action: "lyric") else { return nil }

        let result = try await callAction(sourceID: id,
                                          sourceKey: song.jsSourceKey ?? "local",
                                          action: "lyric",
                                          info: ["musicInfo": musicInfo(of: song)])

        if let text = result as? String, !text.isEmpty { return text }
        if let dict = result as? [String: Any] {
            return (dict["lyric"] as? String) ?? (dict["rawLrc"] as? String)
        }
        return nil
    }

    func resolvePic(song: Song, sourceID: String? = nil) async throws -> String? {
        guard let id = sourceID ?? song.jsSourceID ?? activeSourceID, let source = source(id: id) else { return nil }
        guard supports(source, action: "pic") else { return nil }

        let result = try await callAction(sourceID: id,
                                          sourceKey: song.jsSourceKey ?? "local",
                                          action: "pic",
                                          info: ["musicInfo": musicInfo(of: song)])

        if let text = result as? String, !text.isEmpty { return text }
        if let dict = result as? [String: Any], let url = dict["url"] as? String, !url.isEmpty { return url }
        return nil
    }

    /// 源内搜索（依赖音源声明了 search action）
    func search(sourceID: String,
                sourceKey: String?,
                keyword: String,
                page: Int = 1) async throws -> [LXMusic] {
        guard let source = source(id: sourceID), source.enabled else { throw JSSourceError.noActiveSource }
        guard supports(source, action: "search") else {
            throw JSSourceError.invalidResult("这个音源没有声明 search（只支持 \(source.capabilities?.first?.actions.joined(separator: "/") ?? "-")）")
        }

        let key = sourceKey
            ?? source.capabilities?.first(where: { $0.actions.contains("search") })?.id
            ?? "local"

        let result = try await callAction(sourceID: sourceID,
                                          sourceKey: key,
                                          action: "search",
                                          info: ["keyword": keyword, "page": page, "type": "music"])

        var list: [[String: Any]] = []
        if let dict = result as? [String: Any] {
            list = (dict["list"] as? [[String: Any]]) ?? (dict["data"] as? [[String: Any]]) ?? []
        } else if let array = result as? [[String: Any]] {
            list = array
        }

        return list.compactMap { item -> LXMusic? in
            let title = (item["name"] as? String) ?? (item["title"] as? String) ?? ""
            guard !title.isEmpty else { return nil }
            let mid = (item["songmid"] as? String) ?? (item["id"] as? String) ?? UUID().uuidString
            let raw = (try? JSONSerialization.data(withJSONObject: item))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return LXMusic(id: "\(key)_\(mid)",
                           title: title,
                           artist: (item["singer"] as? String) ?? (item["artist"] as? String) ?? "",
                           album: (item["albumName"] as? String) ?? (item["album"] as? String) ?? "",
                           duration: (item["interval"] as? NSNumber)?.doubleValue ?? 0,
                           artwork: (item["img"] as? String) ?? (item["picUrl"] as? String),
                           platformKey: key,
                           rawJSON: raw)
        }
    }

    /// 调试台入口：完全由外部指定平台 / 码率 / musicInfo
    func callMusicURL(sourceID: String,
                      sourceKey: String,
                      quality: String,
                      musicInfo: [String: Any]) async throws -> String {
        guard let source = source(id: sourceID), source.enabled else {
            throw JSSourceError.noActiveSource
        }
        let runtime = try runtime(for: source)
        guard runtime.handler != nil else { throw JSSourceError.notRegistered }
        try Self.checkHostAPI(runtime.context, sourceName: source.name)

        let info: [String: Any] = [
            "musicInfo": musicInfo,
            "type": quality
        ]

        let result = try await dispatch(runtime: runtime,
                                        sourceKey: sourceKey,
                                        action: "musicUrl",
                                        info: info)

        guard let url = result as? String, !url.isEmpty else {
            throw JSSourceError.invalidResult("\(result ?? "nil")")
        }
        return url
    }

    /// 「测试」按钮用：返回可读的结果描述
    func test(_ song: Song) async -> Result<String, Error> {
        // 演示歌没有平台 ID，音源又不支持搜索时，测了也白测——先说清楚
        let hasSearch = sources.contains { source in
            source.enabled && (source.capabilities?.contains { $0.actions.contains("search") } ?? false)
        }
        if song.jsMusicInfo == nil, !hasSearch {
            return .failure(JSSourceError.invalidResult(
                "这首歌没有平台 ID，当前音源也没声明 search，无法自动匹配。\n" +
                "去「调试台」手填 musicInfo 解析，或者换一个支持 search 的音源。"))
        }

        let result = await PlaybackSourceResolver.resolve(song: song,
                                                          quality: PlaybackSettings.shared.quality,
                                                          force: true)
        switch result {
        case .success(let playback):
            return .success(playback.url.absoluteString)
        case .failure(let error):
            return .failure(error)
        }
    }

    // MARK: 运行时

    private func runtime(for source: JSSource) throws -> Runtime {
        if let runtime = runtimes[source.id], runtime.handler != nil { return runtime }
        let file = folder.appendingPathComponent(source.fileName)
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            throw JSSourceError.fileUnreadable
        }
        let runtime = try makeRuntime(script: text,
                                      scriptName: source.name,
                                      scriptVersion: source.version,
                                      scriptAuthor: source.author,
                                      scriptDesc: source.desc)
        runtime.meta = source
        if runtime.capabilities.isEmpty, let saved = source.capabilities {
            runtime.capabilities = saved
        }
        runtimes[source.id] = runtime
        return runtime
    }

    private func makeRuntime(script: String,
                             scriptName: String = "音源",
                             scriptVersion: String = "1.0.0",
                             scriptAuthor: String = "",
                             scriptDesc: String = "") throws -> Runtime {
        guard let context = JSContext() else {
            throw JSSourceError.compileFailed("JSContext 创建失败")
        }
        let runtime = Runtime(context: context)
        let capsBox = CapsBox()

        context.exceptionHandler = { _, exception in
            print("[JS] exception:", exception?.toString() ?? "unknown")
        }

        // console
        let console = JSValue(newObjectIn: context)
        let logBlock: @convention(block) (JSValue) -> Void = { value in
            print("[JS]", value.toString() ?? "")
        }
        console?.setObject(logBlock, forKeyedSubscript: "log" as NSString)
        console?.setObject(logBlock, forKeyedSubscript: "info" as NSString)
        console?.setObject(logBlock, forKeyedSubscript: "warn" as NSString)
        console?.setObject(logBlock, forKeyedSubscript: "error" as NSString)
        context.setObject(console, forKeyedSubscript: "console" as NSString)

        // lx 运行时
        let lx = JSValue(newObjectIn: context)!

        let events = JSValue(newObjectIn: context)!
        events.setObject("request", forKeyedSubscript: "request" as NSString)
        events.setObject("inited", forKeyedSubscript: "inited" as NSString)
        events.setObject("updateAlert", forKeyedSubscript: "updateAlert" as NSString)
        events.setObject("downloadInfo", forKeyedSubscript: "downloadInfo" as NSString)
        lx.setObject(events, forKeyedSubscript: "EVENT_NAMES" as NSString)

        lx.setObject("2.0.0", forKeyedSubscript: "version" as NSString)
        lx.setObject("mobile", forKeyedSubscript: "env" as NSString)
        lx.setObject("ios", forKeyedSubscript: "platform" as NSString)

        // on(name, handler)
        let onBlock: @convention(block) (String, JSValue) -> Void = { [weak context] name, handler in
            guard let context, name == "request" else { return }
            context.setObject(handler, forKeyedSubscript: "__lxRequestHandler" as NSString)
        }
        lx.setObject(onBlock, forKeyedSubscript: "on" as NSString)

        // send(name, data) —— 重点抓 inited 里的 sources 能力表
        let sendBlock: @convention(block) (String, JSValue) -> Void = { [weak context] name, data in
            guard name == "inited" else { return }
            guard let context else { return }
            guard let json = Self.jsonString(of: data, in: context),
                  let dict = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return }
            let sources = (dict["sources"] as? [String: Any]) ?? dict
            var items: [SourceCapability] = []
            for (key, value) in sources {
                guard let item = value as? [String: Any] else { continue }
                items.append(SourceCapability(
                    id: key,
                    name: item["name"] as? String ?? key,
                    actions: (item["actions"] as? [String]) ?? [],
                    qualities: (item["qualitys"] as? [String]) ?? (item["qualities"] as? [String]) ?? []
                ))
            }
            capsBox.items = items.sorted { $0.id < $1.id }
        }
        lx.setObject(sendBlock, forKeyedSubscript: "send" as NSString)

        // registerMusicSource({ name, version, author, description }) —— 老版本协议
        let registerBlock: @convention(block) (JSValue) -> Void = { [weak context] info in
            guard let context else { return }
            context.setObject(info, forKeyedSubscript: "__lxMeta" as NSString)
        }
        lx.setObject(registerBlock, forKeyedSubscript: "registerMusicSource" as NSString)

        // request(url, options, callback)
        let requestBlock: @convention(block) (String, JSValue, JSValue) -> Void = { [weak context] urlString, options, callback in
            guard let context else { return }
            guard let url = URL(string: urlString) else {
                callback.call(withArguments: ["bad url"])
                return
            }

            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.httpMethod = (options.objectForKeyedSubscript("method")?.toString()) ?? "GET"

            if let headers = options.objectForKeyedSubscript("headers")?.toDictionary() as? [String: Any] {
                for (key, value) in headers {
                    request.setValue("\(value)", forHTTPHeaderField: key)
                }
            }
            if let body = options.objectForKeyedSubscript("body")?.toString() {
                request.httpBody = body.data(using: .utf8)
            }

            URLSession.shared.dataTask(with: request) { data, response, error in
                DispatchQueue.main.async {
                    if let error {
                        callback.call(withArguments: [error.localizedDescription])
                        return
                    }
                    let http = response as? HTTPURLResponse
                    let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                    let payload = JSValue(newObjectIn: context)!
                    payload.setObject(http?.statusCode ?? 0, forKeyedSubscript: "statusCode" as NSString)
                    payload.setObject(text, forKeyedSubscript: "body" as NSString)

                    // 有些上游要读 set-cookie 再回传，headers 必须给
                    let headerValue = JSValue(newObjectIn: context)!
                    if let http {
                        for (key, value) in http.allHeaderFields {
                            headerValue.setObject("\(value)", forKeyedSubscript: String(describing: key) as NSString)
                        }
                    }
                    payload.setObject(headerValue, forKeyedSubscript: "headers" as NSString)
                    callback.call(withArguments: [JSValue(nullIn: context)!, payload])
                }
            }.resume()
        }
        lx.setObject(requestBlock, forKeyedSubscript: "request" as NSString)

        // utils.buffer（Base64 版，够简单源用）
        let utils = JSValue(newObjectIn: context)!
        let buffer = JSValue(newObjectIn: context)!

        let fromBlock: @convention(block) (String, String) -> String = { input, encoding in
            if encoding.lowercased() == "base64" { return input }
            return Data(input.utf8).base64EncodedString()
        }
        let toStringBlock: @convention(block) (String, String) -> String = { input, encoding in
            if encoding.lowercased() == "base64" {
                guard let data = Data(base64Encoded: input, options: .ignoreUnknownCharacters) else { return input }
                return String(data: data, encoding: .utf8) ?? input
            }
            return input
        }
        buffer.setObject(fromBlock, forKeyedSubscript: "from" as NSString)
        buffer.setObject(toStringBlock, forKeyedSubscript: "bufToString" as NSString)
        utils.setObject(buffer, forKeyedSubscript: "buffer" as NSString)
        lx.setObject(utils, forKeyedSubscript: "utils" as NSString)

        // 新版洛雪音源开局就会读 lx.currentScriptInfo.version，缺了直接 TypeError
        let scriptInfo = JSValue(newObjectIn: context)!
        scriptInfo.setObject(scriptName, forKeyedSubscript: "name" as NSString)
        scriptInfo.setObject(scriptVersion, forKeyedSubscript: "version" as NSString)
        scriptInfo.setObject(scriptAuthor, forKeyedSubscript: "author" as NSString)
        scriptInfo.setObject(scriptDesc, forKeyedSubscript: "description" as NSString)
        lx.setObject(scriptInfo, forKeyedSubscript: "currentScriptInfo" as NSString)

        context.setObject(lx, forKeyedSubscript: "lx" as NSString)

        // utils.crypto 的底座：摘要和 AES 都走 CryptoBridge（CommonCrypto）
        let md5Block: @convention(block) (String) -> String = { CryptoBridge.md5($0) }
        let sha1Block: @convention(block) (String) -> String = { CryptoBridge.sha1($0) }
        let aesBlock: @convention(block) (String, String, String, Int, String, Int) -> String = {
            dataB64, keyB64, ivB64, decrypt, mode, pkcs7 in
            let normalized = mode.lowercased().contains("ecb") ? "ecb" : "cbc"
            return CryptoBridge.aes(dataB64: dataB64,
                                    keyB64: keyB64,
                                    ivB64: ivB64.isEmpty ? nil : ivB64,
                                    decrypt: decrypt != 0,
                                    mode: normalized,
                                    pkcs7: pkcs7 != 0) ?? ""
        }
        context.setObject(md5Block, forKeyedSubscript: "__lxMd5" as NSString)
        context.setObject(sha1Block, forKeyedSubscript: "__lxSha1" as NSString)
        context.setObject(aesBlock, forKeyedSubscript: "__lxAes" as NSString)

        _ = context.evaluateScript(Self.cryptoBootstrapJS)

        // 桥：Swift 调进来 → JS 执行 handler → 回调 JSON 回来
        context.evaluateScript("""
        globalThis.__lxDispatch = function (payloadJSON) {
          var cb = globalThis.__lxCallback;
          var fail = function (e) {
            cb(JSON.stringify({ ok: false, error: String((e && e.message) || e) }));
          };
          try {
            var payload = JSON.parse(payloadJSON);
            var fn = globalThis.__lxRequestHandler;
            if (typeof fn !== 'function') { return fail('no request handler'); }
            var ret = fn({ source: payload.source, action: payload.action, info: payload.info });
            Promise.resolve(ret).then(function (value) {
              cb(JSON.stringify({ ok: true, data: value }));
            }).catch(fail);
          } catch (e) { fail(e); }
        };
        """)

        _ = context.evaluateScript(script)
        if let exception = context.exception {
            throw JSSourceError.compileFailed(exception.toString() ?? "unknown")
        }

        runtime.handler = context.objectForKeyedSubscript("__lxRequestHandler")
        runtime.capabilities = capsBox.items
        return runtime
    }

    /// utils.crypto 的 JS 垫片（字节 ↔ base64 自己做，不依赖 btoa）
    private static let cryptoBootstrapJS = """
    (function () {
      var CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

      function bytesToB64(bytes) {
        var out = '';
        for (var i = 0; i < bytes.length; i += 3) {
          var b0 = bytes[i];
          var b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
          var b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
          out += CHARS[b0 >> 2];
          out += CHARS[((b0 & 3) << 4) | (b1 >> 4)];
          out += i + 1 < bytes.length ? CHARS[((b1 & 15) << 2) | (b2 >> 6)] : '=';
          out += i + 2 < bytes.length ? CHARS[b2 & 63] : '=';
        }
        return out;
      }

      function b64ToBytes(b64) {
        var clean = String(b64).replace(/[^A-Za-z0-9+/]/g, '');
        var bytes = [];
        for (var i = 0; i < clean.length; i += 4) {
          var c0 = CHARS.indexOf(clean[i]);
          var c1 = CHARS.indexOf(clean[i + 1]);
          var c2 = CHARS.indexOf(clean[i + 2]);
          var c3 = CHARS.indexOf(clean[i + 3]);
          bytes.push(((c0 << 2) | (c1 >> 4)) & 255);
          if (c2 >= 0) bytes.push((((c1 & 15) << 4) | (c2 >> 2)) & 255);
          if (c3 >= 0) bytes.push((((c2 & 3) << 6) | c3) & 255);
        }
        return bytes;
      }

      function toBytes(value) {
        if (value instanceof ArrayBuffer) return Array.from(new Uint8Array(value));
        if (value && value.buffer instanceof ArrayBuffer) return Array.from(new Uint8Array(value.buffer));
        if (typeof value === 'string') {
          var out = [];
          for (var i = 0; i < value.length; i++) out.push(value.charCodeAt(i) & 255);
          return out;
        }
        return [];
      }

      function toArrayBuffer(bytes) {
        var buffer = new ArrayBuffer(bytes.length);
        var view = new Uint8Array(buffer);
        for (var i = 0; i < bytes.length; i++) view[i] = bytes[i];
        return buffer;
      }

      var crypto = {
        md5: function (input) { return __lxMd5(String(input)); },
        sha1: function (input) { return __lxSha1(String(input)); },
        randomBytes: function (size) {
          var bytes = [];
          for (var i = 0; i < size; i++) bytes.push(Math.floor(Math.random() * 256));
          return toArrayBuffer(bytes);
        },
        aesEncrypt: function (buffer, mode, key, iv) {
          var out = __lxAes(bytesToB64(toBytes(buffer)), bytesToB64(toBytes(key)),
                            iv ? bytesToB64(toBytes(iv)) : '', 0, String(mode || 'aes-128-cbc'), 1);
          return out ? toArrayBuffer(b64ToBytes(out)) : new ArrayBuffer(0);
        },
        aesDecrypt: function (buffer, mode, key, iv) {
          var out = __lxAes(bytesToB64(toBytes(buffer)), bytesToB64(toBytes(key)),
                            iv ? bytesToB64(toBytes(iv)) : '', 1, String(mode || 'aes-128-cbc'), 1);
          return out ? toArrayBuffer(b64ToBytes(out)) : new ArrayBuffer(0);
        }
      };

      if (globalThis.lx && globalThis.lx.utils) {
        globalThis.lx.utils.crypto = crypto;
      }
    })();
    """

    // MARK: 调用

    private func dispatch(runtime: Runtime,
                          sourceKey: String,
                          action: String,
                          info: [String: Any]) async throws -> Any? {

        guard runtime.handler != nil, runtime.handler?.isUndefined == false else {
            throw JSSourceError.notRegistered
        }

        let payload: [String: Any] = [
            "source": sourceKey,
            "action": action,
            "info": info
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            throw JSSourceError.invalidResult("payload 序列化失败")
        }

        return try await withCheckedThrowingContinuation { continuation in
            let context = runtime.context
            let once = OnceFlag()

            let bridge: @convention(block) (String) -> Void = { resultJSON in
                guard once.tryClaim() else { return }
                guard let data = resultJSON.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    continuation.resume(throwing: JSSourceError.invalidResult(resultJSON))
                    return
                }
                if let ok = obj["ok"] as? Bool, ok {
                    continuation.resume(returning: obj["data"])
                } else {
                    continuation.resume(throwing: JSSourceError.jsError(obj["error"] as? String ?? "unknown"))
                }
            }
            context.setObject(bridge, forKeyedSubscript: "__lxCallback" as NSString)

            let call = "globalThis.__lxDispatch(\(jsStringLiteral(json)));"
            _ = context.evaluateScript(call)

            // 超时保护：音源卡死不回，20 秒后直接报错
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                guard once.tryClaim() else { return }
                continuation.resume(throwing: JSSourceError.jsError("解析超时（20 秒）"))
            }
        }
    }

    /// 用 JS 的 JSON.stringify 把任意值转成 JSON 字符串（比 toDictionary 稳）
    private static func jsonString(of value: JSValue, in context: JSContext) -> String? {
        guard let json = context.objectForKeyedSubscript("JSON") else { return nil }
        let result = json.invokeMethod("stringify", withArguments: [value])
        guard let text = result?.toString(), text != "undefined" else { return nil }
        return text
    }

    /// 把任意字符串安全地塞进 JS 源码
    private func jsStringLiteral(_ text: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [text]),
              let json = String(data: data, encoding: .utf8) else { return "\"\"" }
        // json 形如 ["..."]，剥掉方括号就是合法的 JS 字符串字面量
        return String(json.dropFirst().dropLast())
    }

    /// 宿主 API 自检：缺 setTimeout 这类东西时，脚本只会报
    /// "Can't find variable: setTimeout"，看不出是环境问题，先翻译成人话。
    private static func checkHostAPI(_ context: JSContext, sourceName: String) throws {
        let required = ["setTimeout", "clearTimeout"]
        for name in required {
            let value = context.objectForKeyedSubscript(name)
            if value == nil || value!.isUndefined {
                throw JSSourceError.jsError("运行环境缺少 \(name)（\(sourceName) 需要它做超时处理，请升级 App）")
            }
        }
    }

    // MARK: 元信息解析

    /// 读脚本头部注释里的 @name / @author / @version / @description
    private func parseMeta(_ text: String) -> (name: String, author: String, version: String, desc: String) {
        var name = "", author = "", version = "", desc = ""

        let head = String(text.prefix(1200))
        for line in head.components(separatedBy: .newlines) {
            let trimmed = line
                .replacingOccurrences(of: "/*", with: "")
                .replacingOccurrences(of: "*/", with: "")
                .replacingOccurrences(of: "*", with: "")
                .trimmingCharacters(in: .whitespaces)

            func value(_ key: String) -> String? {
                guard trimmed.lowercased().hasPrefix("@\(key)") else { return nil }
                return trimmed.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
            }

            if let v = value("name"), name.isEmpty { name = v }
            if let v = value("author"), author.isEmpty { author = v }
            if let v = value("version"), version.isEmpty { version = v }
            if let v = value("description"), desc.isEmpty { desc = v }
        }
        return (name, author, version, desc)
    }

    // MARK: 索引

    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    private func saveIndex() {
        guard let data = try? JSONEncoder().encode(sources) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([JSSource].self, from: data) else { return }
        sources = saved.filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0.fileName).path) }
    }
}
