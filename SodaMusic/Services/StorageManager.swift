//
//  StorageManager.swift
//  存储空间管理：算沙盒里各块的占用，并提供清理动作
//
//  分三类来源：
//   1. 文件（下载音频 / 插件 / 音源）—— 真实字节
//   2. UserDefaults 里的 JSON（直链缓存 / 歌词缓存 / 收藏历史 / 账号）—— 编码后长度
//   3. Songs 的结构化数据（外部歌库）—— 落在 Documents 的 json
//

import Foundation
import Combine

struct StorageItem: Identifiable {
    enum Kind: String {
        case downloads, plugins, sources, lyrics, links, library, accounts, external
    }

    var id: String { kind.rawValue }
    let kind: Kind
    let title: String
    let detail: String
    let symbol: String
    let hex: UInt32
    var bytes: Int64
    /// nil = 不给清理按钮
    var clear: (() -> Void)?
}

@MainActor
final class StorageManager: ObservableObject {

    static let shared = StorageManager()

    @Published private(set) var items: [StorageItem] = []
    @Published private(set) var totalBytes: Int64 = 0
    @Published private(set) var refreshing = false

    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {}

    private var keys: [String] {
        ["soda.linkCache.v1", "soda.lxAssets.v1", "soda.library.v1",
         "soda.mfAccounts.v1"]
    }

    // MARK: - 统计

    func refresh() {
        refreshing = true
        let downloads = folderSize(docs.appendingPathComponent("SodaDownloads"))
        let plugins = folderSize(docs.appendingPathComponent("MFPlugins"))
        let sources = folderSize(docs.appendingPathComponent("SodaSources"))
        let external = fileSize(docs.appendingPathComponent("external-songs.json"))
        let links = defaultsSize("soda.linkCache.v1")
        let lyrics = defaultsSize("soda.lxAssets.v1")
        let library = defaultsSize("soda.library.v1")
        let accounts = defaultsSize("soda.mfAccounts.v1")

        items = [
            StorageItem(kind: .downloads, title: "已下载歌曲", detail: "\(DownloadManager.shared.finishedItems.count) 首",
                        symbol: "arrow.down.circle", hex: 0x3BE87B, bytes: downloads,
                        clear: { DownloadManager.shared.clearAll() }),
            StorageItem(kind: .plugins, title: "MusicFree 插件", detail: "\(MusicFreeEngine.shared.plugins.count) 个",
                        symbol: "puzzlepiece.extension", hex: 0x7B5CFF, bytes: plugins,
                        clear: {
                            for plugin in MusicFreeEngine.shared.plugins {
                                MusicFreeEngine.shared.remove(plugin.id)
                            }
                        }),
            StorageItem(kind: .sources, title: "洛雪音源", detail: "\(JSSourceEngine.shared.sources.count) 个",
                        symbol: "curlybraces", hex: 0x00C2FF, bytes: sources,
                        clear: {
                            for source in JSSourceEngine.shared.sources {
                                JSSourceEngine.shared.remove(source.id)
                            }
                        }),
            StorageItem(kind: .lyrics, title: "歌词 / 封面缓存", detail: "\(LXAssetStore.shared.assets.count) 首",
                        symbol: "text.quote", hex: 0xFFC94D, bytes: lyrics,
                        clear: { LXAssetStore.shared.clearAll() }),
            StorageItem(kind: .links, title: "直链缓存", detail: "\(LinkCache.shared.count) 条",
                        symbol: "link", hex: 0xFF8A00, bytes: links,
                        clear: { LinkCache.shared.clear() }),
            StorageItem(kind: .external, title: "外部歌库", detail: "\(ExternalLibrary.shared.count) 首",
                        symbol: "music.note.list", hex: 0xFF5CA8, bytes: external,
                        clear: { ExternalLibrary.shared.clearAll() }),
            StorageItem(kind: .library, title: "收藏 / 播放历史", detail: "本地偏好",
                        symbol: "heart.text.square", hex: 0xFF4D6D, bytes: library,
                        clear: nil),
            StorageItem(kind: .accounts, title: "插件账号 / 登录态", detail: "Cookie 与会话",
                        symbol: "person.crop.circle", hex: 0x9AA4B2, bytes: accounts,
                        clear: {
                            MFAccountStore.shared.clearAll()
                            for plugin in MusicFreeEngine.shared.plugins {
                                MusicFreeEngine.shared.invalidateRuntime(plugin.id)
                            }
                        })
        ]

        totalBytes = items.reduce(0) { $0 + $1.bytes }
        refreshing = false
    }

    // MARK: - 大小计算

    private func folderSize(_ url: URL) -> Int64 {
        guard FileManager.default.fileExists(atPath: url.path) else { return 0 }
        let keys: [URLResourceKey] = [.fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(at: url,
                                                              includingPropertiesForKeys: keys,
                                                              options: [.skipsHiddenFiles]) else { return 0 }

        var total: Int64 = 0
        for case let file as URL in enumerator {
            let size = (try? file.resourceValues(forKeys: Set(keys)).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }

    private func fileSize(_ url: URL) -> Int64 {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return 0 }
        return (attrs[.size] as? NSNumber)?.int64Value ?? 0
    }

    private func defaultsSize(_ key: String) -> Int64 {
        Int64(UserDefaults.standard.data(forKey: key)?.count ?? 0)
    }

    /// 百分比用于条形图
    func share(_ item: StorageItem) -> Double {
        guard totalBytes > 0 else { return 0 }
        return Double(item.bytes) / Double(totalBytes)
    }
}
