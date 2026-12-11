//
//  PlatformSearch.swift
//  平台搜索：自己调网易云 / QQ / 酷狗的公开搜索接口，把「歌名 + 歌手」换成平台 ID
//
//  为什么需要：绝大多数洛雪音源只声明了 musicUrl，没有 search。
//  它们要的是 songmid / hash，而我们曲库只有歌名——自己搜一遍就有了。
//  （做法参考 Coda 的 CustomAudioSource.musicInfo）
//

import Foundation

struct PlatformHit {
    let platform: String        // wy / tx / kg
    let title: String
    let artist: String
    let duration: Double        // 秒
    /// 直接能塞给洛雪脚本的 musicInfo
    let musicInfo: [String: Any]
}

enum PlatformSearch {

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 8
        return URLSession(configuration: configuration)
    }()

    private static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    /// 支持的平台（酷我 / 咪咕没有稳定公开搜索，先不做）
    static let supportedPlatforms = ["wy", "tx", "kg"]

    // MARK: 对外

    /// 给某个平台找一条最像的结果，直接返回可用的 musicInfo
    static func bestMusicInfo(platform: String,
                              title: String,
                              artist: String,
                              duration: Double) async -> PlatformHit? {
        let keyword = "\(title) \(artist)".trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return nil }

        let hits: [PlatformHit]
        switch platform {
        case "wy": hits = await netease(keyword)
        case "tx": hits = await qq(keyword)
        case "kg": hits = await kugou(keyword)
        default:   hits = []
        }
        guard !hits.isEmpty else { return nil }

        return hits
            .map { ($0, score(title: title, artist: artist, duration: duration, hit: $0)) }
            .filter { $0.1 >= 50 }
            .max { $0.1 < $1.1 }?
            .0
    }

    /// 三个平台一起搜，按平台分组返回（不做打分，交给调用方展示）
    static func searchAll(keyword: String) async -> [PlatformHit] {
        let trimmed = keyword.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }

        return await withTaskGroup(of: [PlatformHit].self) { group in
            for platform in supportedPlatforms {
                group.addTask {
                    switch platform {
                    case "wy": return await netease(trimmed, limit: 8)
                    case "tx": return await qq(trimmed, limit: 8)
                    case "kg": return await kugou(trimmed, limit: 8)
                    default:   return []
                    }
                }
            }
            var all: [PlatformHit] = []
            for await list in group { all.append(contentsOf: list) }
            // 平台顺序固定：网易 → QQ → 酷狗，同平台内保持接口返回顺序
            let order = ["wy", "tx", "kg"]
            return all.enumerated()
                .sorted { lhs, rhs in
                    let l = order.firstIndex(of: lhs.element.platform) ?? 9
                    let r = order.firstIndex(of: rhs.element.platform) ?? 9
                    return l == r ? lhs.offset < rhs.offset : l < r
                }
                .map(\.element)
        }
    }

    // MARK: 网易云

    private static func netease(_ keyword: String, limit: Int = 10) async -> [PlatformHit] {
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.163.com/api/search/get/web?s=\(encoded)&type=1&limit=\(limit)") else {
            return []
        }
        guard let json = await getJSON(url), 
              let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else { return [] }

        return songs.compactMap { song in
            guard let id = song["id"] as? NSNumber else { return nil }
            let name = song["name"] as? String ?? ""
            let artists = (song["artists"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            let album = (song["album"] as? [String: Any])?["name"] as? String ?? ""
            let ms = (song["duration"] as? NSNumber)?.doubleValue ?? 0

            var info: [String: Any] = [
                "songmid": String(id.int64Value),
                "name": name,
                "singer": artists,
                "albumName": album,
            ]
            if ms > 0 {
                info["interval"] = String(format: "%02d:%02d", Int(ms / 1000) / 60, Int(ms / 1000) % 60)
            }

            return PlatformHit(platform: "wy", title: name, artist: artists,
                               duration: ms / 1000, musicInfo: info)
        }
    }

    // MARK: QQ 音乐

    private static func qq(_ keyword: String, limit: Int = 10) async -> [PlatformHit] {
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://c.y.qq.com/soso/fcgi-bin/client_search_cp?w=\(encoded)&format=json&p=1&n=\(limit)") else {
            return []
        }
        guard let json = await getJSON(url),
              let data = json["data"] as? [String: Any],
              let song = data["song"] as? [String: Any],
              let list = song["list"] as? [[String: Any]] else { return [] }

        return list.compactMap { item in
            guard let mid = item["songmid"] as? String, !mid.isEmpty else { return nil }
            let name = item["songname"] as? String ?? ""
            let mediaMid = item["media_mid"] as? String ?? mid
            let singers = (item["singer"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            let seconds = (item["interval"] as? NSNumber)?.doubleValue ?? 0

            var info: [String: Any] = [
                "songmid": mid,
                "strMediaMid": mediaMid,
                "name": name,
                "singer": singers,
                "albumName": item["albumname"] as? String ?? "",
            ]
            if seconds > 0 {
                info["interval"] = String(format: "%02d:%02d", Int(seconds) / 60, Int(seconds) % 60)
            }

            return PlatformHit(platform: "tx", title: name, artist: singers,
                               duration: seconds, musicInfo: info)
        }
    }

    // MARK: 酷狗

    private static func kugou(_ keyword: String, limit: Int = 10) async -> [PlatformHit] {
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=\(encoded)&page=1&pagesize=\(limit)") else {
            return []
        }
        guard let json = await getJSON(url),
              let data = json["data"] as? [String: Any],
              let info = data["info"] as? [[String: Any]] else { return [] }

        return info.compactMap { item in
            guard let hash = item["hash"] as? String, !hash.isEmpty else { return nil }
            let name = item["songname"] as? String ?? ""
            let singer = item["singername"] as? String ?? ""
            let albumID = (item["album_id"] as? NSNumber)?.int64Value
            let seconds = (item["duration"] as? NSNumber)?.doubleValue ?? 0
            let upper = hash.uppercased()

            var info: [String: Any] = [
                "hash": upper,
                "songmid": upper,
                "name": name,
                "singer": singer,
            ]
            if let albumID { info["albumAudioId"] = String(albumID) }
            if seconds > 0 {
                info["interval"] = String(format: "%02d:%02d", Int(seconds) / 60, Int(seconds) % 60)
            }

            return PlatformHit(platform: "kg", title: name, artist: singer,
                               duration: seconds, musicInfo: info)
        }
    }

    // MARK: 打分 / 请求

    private static func score(title: String, artist: String, duration: Double, hit: PlatformHit) -> Int {
        let wanted = normalize(title)
        let candidate = normalize(hit.title)
        guard !wanted.isEmpty, !candidate.isEmpty else { return 0 }

        var score = 0
        if wanted == candidate { score += 80 }
        else if candidate.contains(wanted) || wanted.contains(candidate) { score += 45 }
        else { return 0 }

        let wantedArtist = normalize(artist)
        if !wantedArtist.isEmpty {
            let hitArtist = normalize(hit.artist)
            if hitArtist.contains(wantedArtist) || wantedArtist.contains(hitArtist) { score += 30 }
        }

        if duration > 1, hit.duration > 1 {
            let delta = abs(duration - hit.duration)
            if delta <= 3 { score += 15 }
            else if delta <= 8 { score += 8 }
        }
        return score
    }

    private static func normalize(_ text: String) -> String {
        var value = text.lowercased()
        for pattern in ["\\([^)]*\\)", "（[^）]*）", "\\[[^]]*\\]", "【[^】]*】"] {
            value = value.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return value.replacingOccurrences(of: " ", with: "")
    }

    private static func getJSON(_ url: URL) async -> [String: Any]? {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json
    }
}
