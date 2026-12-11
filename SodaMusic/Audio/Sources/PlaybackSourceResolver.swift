//
//  PlaybackSourceResolver.swift
//  音源解析总调度：把「听哪首歌」变成「一条能播的地址」
//
//  设计照搬 Coda 那套：
//    1. 候选源全部并行去问，谁先给出能播的地址就用谁
//    2. 每个源 8 秒超时，总 15 秒上限，不让用户干等
//    3. 直链先探测，试听片段直接判死
//    4. 确认没戏的（源, 歌, 档位）记 10 分钟，别反复问
//    5. 顺序按实测延迟排，测过的在前、没测过的垫底
//

import Foundation

struct ResolvedPlayback: Sendable {
    let url: URL
    let headers: [String: String]
    let sourceID: String
    let sourceName: String
    let quality: AudioQuality?
    let bitrateKbps: Int?
}

enum PlaybackResolveError: LocalizedError {
    case noSource
    case allFailed(String)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .noSource:            return "没有可用的音源（先去「音源管理」导入或启用）"
        case .allFailed(let text): return text.isEmpty ? "所有音源都没给出可用地址" : text
        case .timedOut:            return "音源解析超时"
        }
    }
}

@MainActor
enum PlaybackSourceResolver {

    static let perSourceTimeout: TimeInterval = 8
    static let totalTimeout: TimeInterval = 15

    private enum Kind { case lx, musicfree }

    private struct Candidate {
        let id: String
        let kind: Kind
        let name: String
        let explicit: Bool
    }

    // MARK: 入口

    static func resolve(song: Song,
                        quality: AudioQuality,
                        force: Bool = false) async -> Result<ResolvedPlayback, Error> {
        if force { await SourceFailureMemory.shared.forget(songID: song.id) }

        let candidates = candidates(for: song)
        guard !candidates.isEmpty else { return .failure(PlaybackResolveError.noSource) }

        let ordered = candidates.sorted { lhs, rhs in
            if lhs.explicit != rhs.explicit { return lhs.explicit }
            let left = SourceLatencyStore.shared.weight(lhs.id)
            let right = SourceLatencyStore.shared.weight(rhs.id)
            if left != right { return left < right }
            return false
        }

        return await withTaskGroup(of: (Int, Result<ResolvedPlayback, Error>?).self) { group in
            for (index, candidate) in ordered.enumerated() {
                group.addTask { (index, await attempt(candidate, song: song, quality: quality)) }
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(totalTimeout))
                return (-1, nil)
            }

            var reported = [String]()
            for await (index, result) in group {
                if index < 0 { break }
                guard let result else { continue }
                switch result {
                case .success(let playback):
                    group.cancelAll()
                    return .success(playback)
                case .failure(let error):
                    let name = index < ordered.count ? ordered[index].name : "音源"
                    reported.append("\(name)：\(error.localizedDescription)")
                }
            }
            group.cancelAll()
            return .failure(PlaybackResolveError.allFailed(reported.joined(separator: "\n")))
        }
    }

    // MARK: 测速（音源管理页的「检测延迟」）

    /// 对每个启用的洛雪音源各问一次真实直链，返回 sourceID → 毫秒（nil = 这次没通）
    static func measureAll(song: Song, quality: AudioQuality) async -> [String: Int?] {
        var result: [String: Int?] = [:]
        for source in JSSourceEngine.shared.sources where source.enabled {
            let id = "lx:\(source.id)"
            guard let plan = await lxPlan(song: song, sourceID: id, quality: quality) else {
                result[id] = nil
                continue
            }
            let started = Date()
            do {
                let address = try await withTimeout(perSourceTimeout) {
                    try await JSSourceEngine.shared.callMusicURL(sourceID: plan.sourceID,
                                                                sourceKey: plan.sourceKey,
                                                                quality: plan.token,
                                                                musicInfo: plan.musicInfo)
                }
                if let address, !address.isEmpty {
                    let ms = Int(Date().timeIntervalSince(started) * 1000)
                    SourceLatencyStore.shared.record(id, milliseconds: ms)
                    result[id] = ms
                } else {
                    result[id] = nil
                }
            } catch {
                result[id] = nil
            }
        }
        return result
    }

    // MARK: 候选

    private static func candidates(for song: Song) -> [Candidate] {
        var result: [Candidate] = []

        // 洛雪音源：必须声明了 musicUrl
        for source in JSSourceEngine.shared.sources where source.enabled {
            guard let caps = source.capabilities,
                  caps.contains(where: { $0.actions.contains("musicUrl") }) else { continue }
            result.append(Candidate(id: "lx:\(source.id)",
                                    kind: .lx,
                                    name: source.name,
                                    explicit: song.jsSourceID == source.id))
        }

        // MusicFree 插件：只有外部歌（mf- 前缀）才轮得到它
        if song.id.hasPrefix("mf-") {
            for plugin in MusicFreeEngine.shared.plugins where plugin.enabled {
                result.append(Candidate(id: "mf:\(plugin.id)",
                                        kind: .musicfree,
                                        name: plugin.name,
                                        explicit: false))
            }
        }

        return result
    }

    // MARK: 单个源

    private static func attempt(_ candidate: Candidate,
                                song: Song,
                                quality: AudioQuality) async -> Result<ResolvedPlayback, Error>? {
        if await SourceFailureMemory.shared.remembers(candidate.id, song.id, quality) { return nil }

        let started = Date()
        do {
            let raw: (url: URL, headers: [String: String], quality: AudioQuality?)

            switch candidate.kind {
            case .lx:
                guard let plan = await lxPlan(song: song, sourceID: candidate.id, quality: quality) else { return nil }
                let address = try await withTimeout(perSourceTimeout) {
                    try await JSSourceEngine.shared.callMusicURL(sourceID: plan.sourceID,
                                                                sourceKey: plan.sourceKey,
                                                                quality: plan.token,
                                                                musicInfo: plan.musicInfo)
                }
                guard let address, let url = URL(string: address) else {
                    await SourceFailureMemory.shared.remember(candidate.id, song.id, quality)
                    return .failure(JSSourceError.invalidResult("脚本返回的不是地址"))
                }
                raw = (url, [:], quality)

            case .musicfree:
                guard let record = ExternalLibrary.shared.record(id: song.id),
                      let rawJSON = record.mfRawJSON else { return nil }
                let music = MFMusic(id: song.id,
                                    title: song.title,
                                    artist: song.artist,
                                    album: song.album,
                                    artwork: song.coverURL?.absoluteString,
                                    duration: song.duration,
                                    platform: "",
                                    rawJSON: rawJSON)
                let media = try await withTimeout(perSourceTimeout) {
                    try await MusicFreeEngine.shared.mediaSource(pluginID: candidateSourceID(candidate),
                                                                music: music,
                                                                quality: quality.musicFreeCode)
                }
                guard let media else {
                    await SourceFailureMemory.shared.remember(candidate.id, song.id, quality)
                    return .failure(PlaybackResolveError.allFailed("插件没返回地址"))
                }
                raw = (media.url, media.headers, quality)
            }

            // 直链探测：挡试听片段
            var detected: AudioQuality?
            var bitrate: Int?
            if PlaybackSettings.shared.filterTrialLinks {
                if let probe = await LinkProbe.probe(raw.url, durationSeconds: song.duration) {
                    if probe.isTrial {
                        await SourceFailureMemory.shared.remember(candidate.id, song.id, quality)
                        return .failure(PlaybackResolveError.allFailed(
                            "返回的是试听片段（约 \(probe.bitrateKbps ?? 0) kbps）"))
                    }
                    detected = LinkProbe.quality(from: probe)
                    bitrate = probe.bitrateKbps
                }
            }

            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            SourceLatencyStore.shared.record(candidate.id, milliseconds: elapsed)

            return .success(ResolvedPlayback(url: raw.url,
                                             headers: raw.headers,
                                             sourceID: candidate.id,
                                             sourceName: candidate.name,
                                             quality: detected ?? raw.quality,
                                             bitrateKbps: bitrate))

        } catch is TimeoutError {
            // 超时不算"确认没有"，下次还要试
            return nil
        } catch {
            await SourceFailureMemory.shared.remember(candidate.id, song.id, quality)
            return .failure(error)
        }
    }

    private static func candidateSourceID(_ candidate: Candidate) -> String {
        String(candidate.id.dropFirst(3))
    }

    // MARK: 洛雪：平台 + 音质 token

    private struct LXPlan {
        let sourceID: String
        let sourceKey: String
        let token: String
        let musicInfo: [String: Any]
    }

    private static func lxPlan(song: Song, sourceID: String, quality: AudioQuality) async -> LXPlan? {
        let raw = String(sourceID.dropFirst(3))
        guard let source = JSSourceEngine.shared.source(id: raw),
              let caps = source.capabilities else { return nil }

        let usable = caps.filter { $0.actions.contains("musicUrl") }
        guard !usable.isEmpty else { return nil }

        var key = usable.first { $0.id == song.jsSourceKey }?.id ?? usable[0].id
        var info = musicInfo(of: song)

        // 没有 musicInfo（普通曲库歌 / 演示歌）→ 用这个源自己的 search 自动补 ID
        if song.jsMusicInfo == nil {
            if let match = await LXAutoMatcher.shared.match(song: song, quality: quality) {
                key = match.sourceKey
                if let data = match.musicInfoJSON.data(using: .utf8),
                   let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    info = dict
                }
            }
        }

        let declared = usable.first { $0.id == key }?.qualities ?? []

        return LXPlan(sourceID: raw,
                      sourceKey: key,
                      token: token(for: quality, declared: declared),
                      musicInfo: info)
    }

    /// 在脚本声明过的 token 里挑不超过期望的最高档；一个都没声明就用期望值
    static func token(for quality: AudioQuality, declared: [String]) -> String {
        let order = ["128k", "320k", "flac", "flac24bit"]
        let wanted = quality.lxCode
        let known = order.filter { declared.contains($0) }
        guard !known.isEmpty, let limit = order.firstIndex(of: wanted) else { return wanted }
        return known.last { order.firstIndex(of: $0)! <= limit } ?? known[0]
    }

    private static func musicInfo(of song: Song) -> [String: Any] {
        if let json = song.jsMusicInfo,
           let data = json.data(using: .utf8),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return dict
        }
        return [
            "name": song.title,
            "singer": song.artist,
            "albumName": song.album,
            "songmid": song.id,
            "interval": String(format: "%02d:%02d", Int(song.duration) / 60, Int(song.duration) % 60),
        ]
    }

    // MARK: 超时

    private struct TimeoutError: Error {}

    private static func withTimeout<T>(_ seconds: TimeInterval,
                                       _ operation: @escaping () async throws -> T) async throws -> T? {
        try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try? await Task.sleep(for: .seconds(seconds))
                throw TimeoutError()
            }
            defer { group.cancelAll() }
            let first = try await group.next()
            return first ?? nil
        }
    }
}
