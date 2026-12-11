//
//  LibraryStorage.swift
//  本地持久化：喜欢的歌 / 收藏的歌单 / 最近播放 / 播放模式
//
//  用 UserDefaults 存一份 JSON —— 这个体量（几十个 id）不值得上 SwiftData，
//  而且不用建 schema、不用迁移，删 App 才清空。
//

import Foundation

// MARK: - 快照

struct LibrarySnapshot: Codable {
    var version: Int = 1
    var liked: [String] = []
    var collected: [String] = []
    var collectedPlaylists: [String] = []
    var recent: [String] = []
    /// songID -> 上次播放的 unix 时间戳（播放历史页按天分组用）
    var recentAt: [String: Double] = [:]
    var repeatMode: String = "list"
    var appearance: String = "dark"
    /// 播放队列（存 id，不存整条 Song）
    var queueIDs: [String] = []
    var queueCurrentID: String? = nil

    enum CodingKeys: String, CodingKey {
        case version, liked, collected, collectedPlaylists, recent, recentAt, repeatMode, appearance
        case queueIDs, queueCurrentID
    }
}

extension LibrarySnapshot {
    /// 手写解码：老版本没有 recentAt 字段也不能崩
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        liked = try c.decodeIfPresent([String].self, forKey: .liked) ?? []
        collected = try c.decodeIfPresent([String].self, forKey: .collected) ?? []
        collectedPlaylists = try c.decodeIfPresent([String].self, forKey: .collectedPlaylists) ?? []
        recent = try c.decodeIfPresent([String].self, forKey: .recent) ?? []
        recentAt = try c.decodeIfPresent([String: Double].self, forKey: .recentAt) ?? [:]
        repeatMode = try c.decodeIfPresent(String.self, forKey: .repeatMode) ?? "list"
        appearance = try c.decodeIfPresent(String.self, forKey: .appearance) ?? "dark"
        queueIDs = try c.decodeIfPresent([String].self, forKey: .queueIDs) ?? []
        queueCurrentID = try c.decodeIfPresent(String.self, forKey: .queueCurrentID)
    }
}

// MARK: - 读写

enum LibraryStorage {

    private static let key = "soda.library.v1"
    private static let recentLimit = 30

    static func load() -> LibrarySnapshot {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return LibrarySnapshot()
        }
        do {
            return try JSONDecoder().decode(LibrarySnapshot.self, from: data)
        } catch {
            // 结构变了就丢掉重来，别让老数据把 App 卡死
            UserDefaults.standard.removeObject(forKey: key)
            return LibrarySnapshot()
        }
    }

    static func save(_ snapshot: LibrarySnapshot) {
        var snap = snapshot
        if snap.recent.count > recentLimit {
            snap.recent = Array(snap.recent.prefix(recentLimit))
        }
        guard let data = try? JSONEncoder().encode(snap) else { return }
        UserDefaults.standard.set(data, forKey: key)
        UserDefaults.standard.synchronize()
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// 最近播放：新歌顶到最前，重复的挪上来
    static func pushingRecent(_ id: String, into list: [String]) -> [String] {
        var next = list.filter { $0 != id }
        next.insert(id, at: 0)
        return Array(next.prefix(recentLimit))
    }
}
