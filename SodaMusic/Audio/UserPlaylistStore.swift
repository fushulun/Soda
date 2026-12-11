//
//  UserPlaylistStore.swift
//  自建歌单：本地 + 在线 + 已下载的歌都能塞进来
//
//  只存 songID，播放时用 AudioPlayerManager.allSongs 反查——
//  和「播放队列持久化」同一套思路，避免歌的信息在库里存两份。
//

import Foundation
import Combine
import SwiftUI

struct UserPlaylist: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var songIDs: [String] = []
    /// 封面渐变用的两个颜色
    var coverHex: [UInt32] = [0x3BE87B, 0x1FC9C9]
    var symbol: String = "music.note.list"
    var createdAt: Double = Date().timeIntervalSince1970
    var updatedAt: Double = Date().timeIntervalSince1970
}

@MainActor
final class UserPlaylistStore: ObservableObject {

    static let shared = UserPlaylistStore()

    @Published private(set) var playlists: [UserPlaylist] = []

    private let key = "soda.userPlaylists.v1"

    private init() { load() }

    // MARK: 查

    func playlist(id: String) -> UserPlaylist? {
        playlists.first { $0.id == id }
    }

    func contains(songID: String, in playlistID: String) -> Bool {
        playlist(id: playlistID)?.songIDs.contains(songID) ?? false
    }

    /// 某首歌被放进了哪些歌单
    func playlists(containing songID: String) -> [UserPlaylist] {
        playlists.filter { $0.songIDs.contains(songID) }
    }

    // MARK: 改

    @discardableResult
    func create(name: String) -> UserPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let palette = Self.palette(for: trimmed.isEmpty ? "新歌单" : trimmed)
        let playlist = UserPlaylist(name: trimmed.isEmpty ? "未命名歌单" : trimmed,
                                    coverHex: palette.0,
                                    symbol: palette.1)
        playlists.append(playlist)
        save()
        return playlist
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = trimmed
        playlists[index].updatedAt = Date().timeIntervalSince1970
        save()
    }

    func delete(_ id: String) {
        playlists.removeAll { $0.id == id }
        save()
    }

    /// 返回 true 表示真的加进去了（false = 已经在了）
    @discardableResult
    func add(_ songID: String, to playlistID: String) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return false }
        guard !playlists[index].songIDs.contains(songID) else { return false }
        playlists[index].songIDs.append(songID)
        playlists[index].updatedAt = Date().timeIntervalSince1970
        save()
        return true
    }

    func remove(_ songID: String, from playlistID: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].songIDs.removeAll { $0 == songID }
        playlists[index].updatedAt = Date().timeIntervalSince1970
        save()
    }

    func move(in playlistID: String, from source: IndexSet, to destination: Int) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].songIDs.move(fromOffsets: source, toOffset: destination)
        playlists[index].updatedAt = Date().timeIntervalSince1970
        save()
    }

    // MARK: 反查

    /// 把 songID 变成真 Song（查不到的跳过：歌被删了 / 插件卸载了）
    func songs(in playlist: UserPlaylist, allSongs: [Song]) -> [Song] {
        let map = Dictionary(allSongs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return playlist.songIDs.compactMap { map[$0] }
    }

    // MARK: 持久化

    private func save() {
        guard let data = try? JSONEncoder().encode(playlists) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([UserPlaylist].self, from: data) else { return }
        playlists = saved.sorted { $0.updatedAt > $1.updatedAt }
    }

    private static func palette(for text: String) -> ([UInt32], String) {
        let presets: [([UInt32], String)] = [
            ([0x3BE87B, 0x1FC9C9], "music.note.list"),
            ([0x7B5CFF, 0xFF5CA8], "heart.text.square"),
            ([0xFF8A00, 0xFF2D55], "flame"),
            ([0x00C2FF, 0x0057FF], "moon.stars"),
            ([0xC9A227, 0x6B4E1F], "sun.max"),
        ]
        let index = ((text.hashValue % presets.count) + presets.count) % presets.count
        return presets[index]
    }
}
