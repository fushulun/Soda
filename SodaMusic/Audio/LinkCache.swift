//
//  LinkCache.swift
//  直链缓存：调试台里解析出来的 URL 可以绑到某首歌上，
//  之后这首歌直接播这条链，不用再过一遍 JS 音源。
//
//  注意：这类直链是有时效的（平台 token 通常几小时到几天），
//  过期了就在调试台里重解析一次覆盖掉。
//

import Foundation
import Combine

struct CachedLink: Codable, Equatable {
    var url: String
    var savedAt: TimeInterval
}

@MainActor
final class LinkCache: ObservableObject {

    static let shared = LinkCache()

    @Published private(set) var links: [String: CachedLink] = [:]

    private let key = "soda.linkCache.v1"

    private init() { load() }

    var count: Int { links.count }

    func url(for songID: String) -> URL? {
        guard let raw = links[songID]?.url else { return nil }
        return URL(string: raw)
    }

    func link(for songID: String) -> CachedLink? { links[songID] }

    func store(_ url: URL, for songID: String) {
        links[songID] = CachedLink(url: url.absoluteString,
                                   savedAt: Date().timeIntervalSince1970)
        _ = enforceLimit(CachePolicy.shared.linkLimit)
        save()
    }

    func remove(_ songID: String) {
        links.removeValue(forKey: songID)
        save()
    }

    /// 超过上限就按 savedAt 从旧到新删
    @discardableResult
    func enforceLimit(_ max: Int) -> Int {
        guard max > 0, links.count > max else { return 0 }

        let overflow = links.count - max
        let victims = links
            .sorted { $0.value.savedAt < $1.value.savedAt }
            .prefix(overflow)
            .map { $0.key }

        for id in victims { links.removeValue(forKey: id) }
        persist()
        return victims.count
    }

    func clear() {
        links = [:]
        save()
    }

    /// 「3 分钟前 / 昨天」这种
    func savedText(for songID: String) -> String {
        guard let stamp = links[songID]?.savedAt else { return "" }
        let date = Date(timeIntervalSince1970: stamp)
        let seconds = max(0, Date().timeIntervalSince(date))
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }
        if Calendar.current.isDateInToday(date) { return "今天" }
        if Calendar.current.isDateInYesterday(date) { return "昨天" }
        let formatter = DateFormatter()
        formatter.dateFormat = "M 月 d 日"
        return formatter.string(from: date)
    }

    // MARK: 存储

    private func save() {
        guard let data = try? JSONEncoder().encode(links) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: CachedLink].self, from: data) else { return }
        links = saved
    }
}
