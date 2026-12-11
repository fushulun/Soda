//
//  LXAutoMatcher.swift
//  自动补 ID：让"导入音源后直接点歌就能听"成立
//
//  问题：洛雪脚本要的是平台内部 ID（songmid / hash），而我们的曲库只有自己的歌。
//  解法：用音源自己的 search 能力，拿「歌名 + 歌手」去搜一遍，把最像的那条
//  结果（脚本自己给的 musicInfo）绑到这首歌上，然后正常解析。
//
//  只对声明了 search 的音源有效；匹配结果缓存，同一首歌不会每次都搜。
//

import Foundation
import Combine

struct LXMatch: Codable, Equatable {
    var sourceID: String
    var sourceKey: String      // wy / tx / kg …
    var musicInfoJSON: String
    var title: String
    var artist: String
    var matchedAt: Double
}

@MainActor
final class LXAutoMatcher: ObservableObject {

    static let shared = LXAutoMatcher()

    @Published private(set) var matches: [String: LXMatch] = [:]

    private let key = "soda.lxMatch.v1"

    private init() { load() }

    // MARK: 查 / 存

    func match(for songID: String) -> LXMatch? { matches[songID] }

    func store(_ match: LXMatch, for songID: String) {
        matches[songID] = match
        persist()
    }

    func forget(songID: String) {
        matches.removeValue(forKey: songID)
        persist()
    }

    func clear() {
        matches = [:]
        persist()
    }

    // MARK: 匹配

    /// 用所有"支持 search 且启用"的音源搜一遍，返回最像的一条
    func match(song: Song, quality: AudioQuality) async -> LXMatch? {
        if let cached = matches[song.id] { return cached }

        let keyword = "\(song.title) \(song.artist)".trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return nil }

        var best: (LXMatch, Int)?

        for source in JSSourceEngine.shared.sources where source.enabled {
            guard let caps = source.capabilities,
                  let searchable = caps.first(where: { $0.actions.contains("search") }) else { continue }

            guard let list = try? await JSSourceEngine.shared.search(sourceID: source.id,
                                                                    sourceKey: searchable.id,
                                                                    keyword: keyword),
                  !list.isEmpty else { continue }

            for item in list.prefix(10) {
                let score = Self.score(song: song, candidate: item)
                guard score >= 60 else { continue }
                let match = LXMatch(sourceID: source.id,
                                    sourceKey: item.platformKey,
                                    musicInfoJSON: item.rawJSON,
                                    title: item.title,
                                    artist: item.artist,
                                    matchedAt: Date().timeIntervalSince1970)
                if best == nil || score > best!.1 {
                    best = (match, score)
                }
            }
        }

        if best == nil {
            best = await platformMatch(song: song)
        }

        guard let best else { return nil }
        store(best.0, for: song.id)
        return best.0
    }

    /// 音源自己没有 search 时：直接调平台搜索接口补 ID（网易 / QQ / 酷狗）
    private func platformMatch(song: Song) async -> (LXMatch, Int)? {
        var best: (LXMatch, Int)?

        for source in JSSourceEngine.shared.sources where source.enabled {
            let platforms = (source.capabilities ?? [])
                .filter { $0.actions.contains("musicUrl") }
                .map(\.id)
                .filter { PlatformSearch.supportedPlatforms.contains($0) }

            for platform in platforms {
                guard let hit = await PlatformSearch.bestMusicInfo(platform: platform,
                                                                   title: song.title,
                                                                   artist: song.artist,
                                                                   duration: song.duration) else { continue }
                guard let data = try? JSONSerialization.data(withJSONObject: hit.musicInfo),
                      let json = String(data: data, encoding: .utf8) else { continue }

                let match = LXMatch(sourceID: source.id,
                                    sourceKey: platform,
                                    musicInfoJSON: json,
                                    title: hit.title,
                                    artist: hit.artist,
                                    matchedAt: Date().timeIntervalSince1970)
                // 平台搜索已经按分数筛过，这里给个固定分，先到先得
                if best == nil { best = (match, 70) }
            }
            if best != nil { break }
        }

        return best
    }

    /// 打分：标题完全一致最高，其次包含；歌手对上加分；时长接近加分
    private static func score(song: Song, candidate: LXMusic) -> Int {
        let wantedTitle = normalize(song.title)
        let candidateTitle = normalize(candidate.title)
        guard !wantedTitle.isEmpty, !candidateTitle.isEmpty else { return 0 }

        var score = 0
        if wantedTitle == candidateTitle {
            score += 80
        } else if candidateTitle.contains(wantedTitle) || wantedTitle.contains(candidateTitle) {
            score += 50
        } else {
            return 0
        }

        let wantedArtist = normalize(song.artist)
        let candidateArtist = normalize(candidate.artist
            .replacingOccurrences(of: "、", with: "/")
            .replacingOccurrences(of: ",", with: "/"))
        if !wantedArtist.isEmpty, !candidateArtist.isEmpty {
            let parts = candidateArtist.split(separator: "/").map(String.init)
            if parts.contains(where: { $0.contains(wantedArtist) || wantedArtist.contains($0) }) {
                score += 30
            }
        }

        if song.duration > 1, candidate.duration > 1 {
            if abs(song.duration - candidate.duration) <= 3 { score += 15 }
            else if abs(song.duration - candidate.duration) <= 8 { score += 8 }
        }

        return score
    }

    /// 去掉括号内容、空格、大小写差异，只留能比的东西
    private static func normalize(_ text: String) -> String {
        var value = text.lowercased()
        for pattern in ["\\([^)]*\\)", "（[^）]*）", "\\[[^]]*\\]", "【[^】]*】"] {
            value = value.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        value = value.replacingOccurrences(of: " ", with: "")
        value = value.replacingOccurrences(of: "　", with: "")
        return value
    }

    // MARK: 持久化

    private func persist() {
        guard let data = try? JSONEncoder().encode(matches) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: LXMatch].self, from: data) else { return }
        matches = saved
    }
}
