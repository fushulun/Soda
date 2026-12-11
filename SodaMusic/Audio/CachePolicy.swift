//
//  CachePolicy.swift
//  缓存上限：直链 / 歌词封面 / 下载音频，各有一条线，超了自动按 LRU 淘汰
//

import Foundation
import Combine

@MainActor
final class CachePolicy: ObservableObject {

    static let shared = CachePolicy()

    /// 0 = 不限
    @Published private(set) var linkLimit: Int = 300
    /// 0 = 不限
    @Published private(set) var assetLimit: Int = 500
    /// 0 = 不限
    @Published private(set) var downloadLimitMB: Int = 2048

    @Published private(set) var lastEnforced: String?

    private let key = "soda.cachePolicy.v1"

    private struct Snapshot: Codable {
        var linkLimit: Int
        var assetLimit: Int
        var downloadLimitMB: Int
    }

    private init() {
        load()
    }

    // MARK: 设置

    func setLinkLimit(_ value: Int) {
        linkLimit = max(0, value)
        persist()
        enforceAll()
    }

    func setAssetLimit(_ value: Int) {
        assetLimit = max(0, value)
        persist()
        enforceAll()
    }

    func setDownloadLimit(_ megabytes: Int) {
        downloadLimitMB = max(0, megabytes)
        persist()
        enforceAll()
    }

    // MARK: 执行

    /// 返回这次一共清掉了多少（条目数 + 音频字节数摘要）
    @discardableResult
    func enforceAll() -> (links: Int, assets: Int, bytes: Int64) {
        let links = LinkCache.shared.enforceLimit(linkLimit)
        let assets = LXAssetStore.shared.enforceLimit(assetLimit)
        let bytes = DownloadManager.shared.enforceByteLimit(Int64(downloadLimitMB) * 1024 * 1024)

        if links + assets > 0 || bytes > 0 {
            var parts: [String] = []
            if links > 0 { parts.append("直链 \(links) 条") }
            if assets > 0 { parts.append("歌词 \(assets) 首") }
            if bytes > 0 { parts.append("音频 \(ByteFmt.text(bytes))") }
            lastEnforced = parts.joined(separator: " · ")
        }
        return (links, assets, bytes)
    }

    // MARK: 文案

    func linkText() -> String { linkLimit == 0 ? "不限" : "\(linkLimit) 条" }
    func assetText() -> String { assetLimit == 0 ? "不限" : "\(assetLimit) 首" }
    func downloadText() -> String {
        guard downloadLimitMB > 0 else { return "不限" }
        return downloadLimitMB >= 1024
            ? String(format: "%.1f GB", Double(downloadLimitMB) / 1024)
            : "\(downloadLimitMB) MB"
    }

    // MARK: 持久化

    private func persist() {
        let snapshot = Snapshot(linkLimit: linkLimit,
                                assetLimit: assetLimit,
                                downloadLimitMB: downloadLimitMB)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        linkLimit = snapshot.linkLimit
        assetLimit = snapshot.assetLimit
        downloadLimitMB = snapshot.downloadLimitMB
    }
}
