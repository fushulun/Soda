//
//  PlaybackActivity.swift
//  App 与 Widget 共享：灵动岛 / 锁屏实时活动的数据契约
//
//  这个文件同时被 App target 和 SodaMusicWidget target 编译，
//  所以里面不能引用任何 App 专有的类型（Soda 主题、AudioPlayerManager 都不行）。
//

import Foundation
import SwiftUI

import ActivityKit

/// 颜色工具：Widget 里没有 App 的 Soda 主题，只能自带一个
enum LiveColor {
    static func hex(_ value: UInt32, alpha: Double = 1) -> Color {
        Color(.sRGB,
              red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255,
              opacity: alpha)
    }

    /// 主色（汽水绿）
    static let accent = hex(0x3BE87B)
    static let ink = hex(0x08080A)
}

struct PlaybackActivityAttributes: ActivityAttributes {

    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var isPlaying: Bool
        /// 这首歌"开始播放"的时间点，锁屏进度条靠它自己走，不用频繁更新
        var startedAt: Date
        var duration: Double
        var coverHex: UInt32
        var symbol: String
    }

    var songID: String
}

typealias PlaybackActivityContent = PlaybackActivityAttributes.ContentState
