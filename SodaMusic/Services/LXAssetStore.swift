//
//  LXAssetStore.swift
//  洛雪音源给的补充资源：歌词、封面
//
//  来源是 request({action:'lyric'}) / request({action:'pic'})。
//  拿到就按 songID 存下来，下次播放直接套用，不用再问。
//

import Foundation
import Combine

struct LXAsset: Codable {
    var songID: String
    var lyric: String?
    var pic: String?
    var fetchedAt: Double
    /// true = 用户手动导入的 .lrc（优先级最高，插件不再覆盖）
    var manual: Bool? = nil
}

@MainActor
final class LXAssetStore: ObservableObject {

    static let shared = LXAssetStore()

    @Published private(set) var assets: [String: LXAsset] = [:]

    private let key = "soda.lxAssets.v1"

    private init() { load() }

    func asset(for songID: String) -> LXAsset? { assets[songID] }

    func lyrics(for songID: String) -> [LyricLine]? {
        guard let raw = assets[songID]?.lyric, !raw.isEmpty else { return nil }
        return LyricsParser.parse(raw)
    }

    func artworkURL(for songID: String) -> URL? {
        guard let raw = assets[songID]?.pic, !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    func saveLyric(_ lyric: String, songID: String, manual: Bool = false) {
        var asset = assets[songID] ?? LXAsset(songID: songID, fetchedAt: Date().timeIntervalSince1970)
        asset.lyric = lyric
        asset.fetchedAt = Date().timeIntervalSince1970
        if manual { asset.manual = true }
        assets[songID] = asset
        _ = enforceLimit(CachePolicy.shared.assetLimit)
        persist()
    }

    /// 这首歌的歌词是不是用户手动导入的
    func isManual(_ songID: String) -> Bool {
        assets[songID]?.manual == true
    }

    /// 只清歌词，保留封面
    func clearLyric(_ songID: String) {
        guard var asset = assets[songID] else { return }
        asset.lyric = nil
        asset.manual = nil
        assets[songID] = asset
        persist()
    }

    func savePic(_ pic: String, songID: String) {
        var asset = assets[songID] ?? LXAsset(songID: songID, fetchedAt: Date().timeIntervalSince1970)
        asset.pic = pic
        asset.fetchedAt = Date().timeIntervalSince1970
        assets[songID] = asset
        persist()
    }

    func clear(_ songID: String) {
        assets.removeValue(forKey: songID)
        persist()
    }

    /// 超过上限就按 fetchedAt 从旧到新删
    @discardableResult
    func enforceLimit(_ max: Int) -> Int {
        guard max > 0, assets.count > max else { return 0 }

        let overflow = assets.count - max
        let victims = assets
            .filter { $0.value.manual != true }        // 手动导入的歌词不清
            .sorted { $0.value.fetchedAt < $1.value.fetchedAt }
            .prefix(overflow)
            .map { $0.key }

        for id in victims { assets.removeValue(forKey: id) }
        persist()
        return victims.count
    }

    func clearAll() {
        assets.removeAll()
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(Array(assets.values)) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([LXAsset].self, from: data) else { return }
        assets = Dictionary(uniqueKeysWithValues: saved.map { ($0.songID, $0) })
    }
}
