//
//  MFBridge.swift
//  把插件的 MFMusic 变成 App 里的 Song（注册进外部库 + 播放）
//

import Foundation
import SwiftUI

@MainActor
enum MFBridge {

    static func paletteHex(for text: String) -> [UInt32] {
        let presets: [[UInt32]] = [
            [0x3BE87B, 0x1FC9C9],
            [0x7B5CFF, 0xFF5CA8],
            [0xFF8A00, 0xFF2D55],
            [0x00C2FF, 0x0057FF],
            [0xC9A227, 0x6B4E1F]
        ]
        let index = ((text.hashValue % presets.count) + presets.count) % presets.count
        return presets[index]
    }

    static func paletteColors(for text: String) -> [Color] {
        paletteHex(for: text).map { Color(hex: $0) }
    }

    static func makeSong(_ music: MFMusic) -> Song {
        Song(
            id: "mf-\(music.id)",
            title: music.title,
            artist: music.artist.isEmpty ? "未知歌手" : music.artist,
            album: music.album.isEmpty ? music.platform : music.album,
            duration: max(30, music.duration),
            cover: paletteColors(for: music.title),
            symbol: "music.note",
            tags: [music.platform],
            likeBase: 0,
            commentBase: 0,
            shareBase: 0,
            lyrics: [],
            audioURL: nil,
            coverURL: URL(string: music.artwork ?? "")
        )
    }

    /// 注册进外部库：喜欢 / 历史 / 队列都能反查，重播还能重新解析
    @discardableResult
    static func register(_ music: MFMusic, pluginID: String?) -> Song {
        ExternalLibrary.shared.register(
            makeSong(music),
            coverHex: paletteHex(for: music.title),
            platform: music.platform,
            mfPluginID: pluginID,
            mfRawJSON: music.rawJSON
        )
    }

    static func songID(for music: MFMusic) -> String { "mf-\(music.id)" }
}
