//
//  ExternalLibrary.swift
//  外部来源（MusicFree 等）的歌，落盘成"正式歌单里的歌"
//
//  为什么要这一步：搜索结果原本是临时 Song，关掉就没了，收藏里也反查不到。
//  这里把它的元信息 + 解析所需信息（插件 id / rawMusicItem）一起存下来，
//  之后「我喜欢的音乐」「播放历史」「播放队列」都能正常反查和重播。
//

import Foundation
import SwiftUI
import Combine

struct ExternalSongRecord: Codable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var coverHex: [UInt32]
    var symbol: String
    var tags: [String]
    var coverURL: String?
    var platform: String
    var addedAt: Double
    /// 重播时用来重新解析直链
    var mfPluginID: String?
    var mfRawJSON: String?
    /// 缓存下来的 LRC 原文（老数据没有这个字段，解码时会走默认值）
    var lyricsLRC: String?
    /// 翻译歌词的 LRC
    var translatedLRC: String?
}

extension ExternalSongRecord {
    enum CodingKeys: String, CodingKey {
        case id, title, artist, album, duration, coverHex, symbol, tags
        case coverURL, platform, addedAt, mfPluginID, mfRawJSON, lyricsLRC, translatedLRC
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        artist = try c.decode(String.self, forKey: .artist)
        album = try c.decode(String.self, forKey: .album)
        duration = try c.decode(Double.self, forKey: .duration)
        coverHex = try c.decodeIfPresent([UInt32].self, forKey: .coverHex) ?? []
        symbol = try c.decodeIfPresent(String.self, forKey: .symbol) ?? "music.note"
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        coverURL = try c.decodeIfPresent(String.self, forKey: .coverURL)
        platform = try c.decodeIfPresent(String.self, forKey: .platform) ?? ""
        addedAt = try c.decodeIfPresent(Double.self, forKey: .addedAt) ?? 0
        mfPluginID = try c.decodeIfPresent(String.self, forKey: .mfPluginID)
        mfRawJSON = try c.decodeIfPresent(String.self, forKey: .mfRawJSON)
        lyricsLRC = try c.decodeIfPresent(String.self, forKey: .lyricsLRC)
        translatedLRC = try c.decodeIfPresent(String.self, forKey: .translatedLRC)
    }
}

@MainActor
final class ExternalLibrary: ObservableObject {

    static let shared = ExternalLibrary()

    @Published private(set) var songs: [Song] = []
    @Published private(set) var records: [ExternalSongRecord] = []

    private let fileURL: URL

    private init() {
        fileURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("external-songs.json")
        load()
    }

    var count: Int { records.count }

    func record(id: String) -> ExternalSongRecord? {
        records.first { $0.id == id }
    }

    func song(id: String) -> Song? {
        songs.first { $0.id == id }
    }

    /// 注册（或更新）一首外部歌；返回可以直接拿去播的 Song
    @discardableResult
    func register(_ song: Song,
                  coverHex: [UInt32],
                  platform: String = "",
                  mfPluginID: String? = nil,
                  mfRawJSON: String? = nil) -> Song {
        let record = ExternalSongRecord(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            duration: song.duration,
            coverHex: coverHex,
            symbol: song.symbol,
            tags: song.tags,
            coverURL: song.coverURL?.absoluteString,
            platform: platform,
            addedAt: Date().timeIntervalSince1970,
            mfPluginID: mfPluginID,
            mfRawJSON: mfRawJSON,
            lyricsLRC: record(id: song.id)?.lyricsLRC,
            translatedLRC: record(id: song.id)?.translatedLRC
        )

        if let index = records.firstIndex(where: { $0.id == song.id }) {
            records[index] = record
        } else {
            records.append(record)
        }
        rebuild()
        save()
        return songs.first { $0.id == song.id } ?? song
    }

    /// 插件给了 LRC 就存起来，下次不用再问
    func updateLyrics(id: String, lrc: String, translated: String? = nil) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].lyricsLRC = lrc
        if let translated, !translated.isEmpty {
            records[index].translatedLRC = translated
        }
        rebuild()
        save()
    }

    func lyrics(id: String) -> [LyricLine] {
        guard let lrc = record(id: id)?.lyricsLRC, !lrc.isEmpty else { return [] }
        return LyricsParser.parse(lrc)
    }

    func clearAll() {
        records.removeAll()
        rebuild()
        save()
    }

    func remove(_ id: String) {
        records.removeAll { $0.id == id }
        rebuild()
        save()
    }

    // MARK: 内部

    private func rebuild() {
        songs = records.map { record in
            Song(
                id: record.id,
                title: record.title,
                artist: record.artist,
                album: record.album,
                duration: record.duration,
                cover: (record.coverHex.isEmpty ? [0x3BE87B, 0x1FC9C9] : record.coverHex).map { Color(hex: $0) },
                symbol: record.symbol,
                tags: record.tags,
                likeBase: 0,
                commentBase: 0,
                shareBase: 0,
                lyrics: record.lyricsLRC.map { LyricsParser.parse($0) } ?? [],
                audioURL: nil,
                coverURL: record.coverURL.flatMap { URL(string: $0) },
                translatedLyrics: record.translatedLRC.map { LyricsParser.parse($0) } ?? []
            )
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([ExternalSongRecord].self, from: data) else { return }
        records = saved
        rebuild()
    }
}
