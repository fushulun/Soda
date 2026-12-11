//
//  LocalMusicLibrary.swift
//  本地音乐：从「文件」App 导入音频，读写都在 Documents/LocalMusic
//
//  为什么单独一个库而不是塞进 ExternalLibrary：
//  外部库存的是"怎么去解析"（插件 id + 原始 JSON），本地歌存的是"文件在哪"，
//  生命周期和清理方式都不一样，混在一起后面会互相拖累。
//

import Foundation
import AVFoundation
import Combine
import SwiftUI

struct LocalTrack: Codable, Identifiable, Equatable {
    var id: String
    var fileName: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var artworkFile: String?
    var addedAt: Double
}

@MainActor
final class LocalMusicLibrary: ObservableObject {

    static let shared = LocalMusicLibrary()

    @Published private(set) var tracks: [LocalTrack] = []
    @Published private(set) var importing: Int = 0

    private let root: URL

    private init() {
        root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LocalMusic", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("artwork", isDirectory: true),
                                                 withIntermediateDirectories: true)
        load()
    }

    // MARK: - 映射成 Song

    var songs: [Song] {
        tracks.map { track in
            Song(
                id: "local-\(track.id)",
                title: track.title,
                artist: track.artist.isEmpty ? "未知歌手" : track.artist,
                album: track.album.isEmpty ? "本地音乐" : track.album,
                duration: max(1, track.duration),
                cover: Self.palette(for: track.title),
                symbol: "internaldrive",
                tags: ["本地"],
                likeBase: 0,
                commentBase: 0,
                shareBase: 0,
                lyrics: [],
                audioURL: audioFileURL(track),
                coverURL: track.artworkFile.flatMap { root.appendingPathComponent("artwork/\($0)") }
            )
        }
    }

    func audioFileURL(_ track: LocalTrack) -> URL? {
        let url = root.appendingPathComponent(track.fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func isImportedFile(_ url: URL) -> Bool {
        url.path.hasPrefix(root.path)
    }

    var totalBytes: Int64 {
        tracks.reduce(0) { partial, track in
            partial + size(of: root.appendingPathComponent(track.fileName))
                + (track.artworkFile.map { size(of: root.appendingPathComponent("artwork/\($0)")) } ?? 0)
        }
    }

    private static func palette(for text: String) -> [Color] {
        let presets: [[UInt32]] = [
            [0x3BE87B, 0x1FC9C9],
            [0x7B5CFF, 0xFF5CA8],
            [0xFF8A00, 0xFF2D55],
            [0x00C2FF, 0x0057FF],
            [0xC9A227, 0x6B4E1F]
        ]
        let index = ((text.hashValue % presets.count) + presets.count) % presets.count
        return presets[index].map { Color(hex: $0) }
    }

    // MARK: - 导入

    /// 返回 (成功, 失败)
    @discardableResult
    func importFiles(_ urls: [URL]) async -> (added: Int, failed: Int) {
        var added = 0
        var failed = 0

        for url in urls {
            importing += 1
            defer { importing -= 1 }

            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            do {
                let track = try await importOne(url)
                tracks.append(track)
                added += 1
            } catch {
                failed += 1
            }
        }

        tracks.sort { $0.addedAt > $1.addedAt }
        save()
        return (added, failed)
    }

    private func importOne(_ source: URL) async throws -> LocalTrack {
        let fm = FileManager.default
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension
        let id = UUID().uuidString
        let fileName = "\(id).\(ext)"
        let destination = root.appendingPathComponent(fileName)

        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: source, to: destination)
        let audioURL = destination
        let meta = await Self.readMetadata(audioURL)

        var artworkFile: String?
        if let data = meta.artwork, !data.isEmpty {
            let name = "\(id).jpg"
            let artworkURL = root.appendingPathComponent("artwork/\(name)")
            try? data.write(to: artworkURL, options: .atomic)
            artworkFile = name
        }

        let fallbackTitle = source.deletingPathExtension().lastPathComponent
        return LocalTrack(id: id,
                          fileName: fileName,
                          title: meta.title?.isEmpty == false ? meta.title! : fallbackTitle,
                          artist: meta.artist ?? "",
                          album: meta.album ?? "",
                          duration: meta.duration,
                          artworkFile: artworkFile,
                          addedAt: Date().timeIntervalSince1970)
    }

    private struct Metadata {
        var title: String?
        var artist: String?
        var album: String?
        var duration: Double
        var artwork: Data?
    }

    private static func readMetadata(_ url: URL) async -> Metadata {
        let asset = AVURLAsset(url: url)
        var meta = Metadata(duration: 0)

        if let duration = try? await asset.load(.duration) {
            let seconds = CMTimeGetSeconds(duration)
            if seconds.isFinite { meta.duration = seconds }
        }

        guard let items = try? await asset.load(.commonMetadata) else { return meta }

        for item in items {
            guard let key = item.commonKey?.rawValue else { continue }
            switch key {
            case "title":
                meta.title = try? await item.load(.stringValue)
            case "artist":
                meta.artist = try? await item.load(.stringValue)
            case "albumName":
                meta.album = try? await item.load(.stringValue)
            case "artwork":
                meta.artwork = try? await item.load(.dataValue)
            default:
                break
            }
        }
        return meta
    }

    // MARK: - 删除

    func delete(_ id: String) {
        guard let track = tracks.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: root.appendingPathComponent(track.fileName))
        if let artwork = track.artworkFile {
            try? FileManager.default.removeItem(at: root.appendingPathComponent("artwork/\(artwork)"))
        }
        tracks.removeAll { $0.id == id }
        save()
    }

    func clearAll() {
        for track in tracks {
            try? FileManager.default.removeItem(at: root.appendingPathComponent(track.fileName))
            if let artwork = track.artworkFile {
                try? FileManager.default.removeItem(at: root.appendingPathComponent("artwork/\(artwork)"))
            }
        }
        tracks.removeAll()
        save()
    }

    // MARK: - 索引

    private var indexURL: URL { root.appendingPathComponent("index.json") }

    private func save() {
        guard let data = try? JSONEncoder().encode(tracks) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([LocalTrack].self, from: data) else { return }
        tracks = saved.filter { track in
            FileManager.default.fileExists(atPath: root.appendingPathComponent(track.fileName).path)
        }
    }

    private func size(of url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }
}
