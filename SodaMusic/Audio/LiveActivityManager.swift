//
//  LiveActivityManager.swift
//  灵动岛 / 锁屏实时活动：开播时起一个 Live Activity，暂停时改状态，切歌时换内容
//
//  设计取舍：锁屏那张卡片的进度条用 `ProgressView(timerInterval:)` 自己走，
//  所以这里只在「换歌 / 播放暂停」时更新，不按秒推 Activity——省电，也不容易被系统限流。
//

import Foundation
import Combine

import ActivityKit
import UIKit
import SwiftUI

@MainActor
final class LiveActivityManager {

    static let shared = LiveActivityManager()

    private weak var player: AudioPlayerManager?
    private var bag = Set<AnyCancellable>()
    private var currentSongID: String?

    private var activity: Activity<PlaybackActivityAttributes>?

    private init() {}

    func bind(to player: AudioPlayerManager) {
        guard self.player == nil else { return }
        self.player = player

        player.$currentSong
            .removeDuplicates { $0?.id == $1?.id }
            .sink { [weak self] song in
                guard let self else { return }
                if song == nil {
                    self.end()
                } else {
                    self.sync(player: player, force: true)
                }
            }
            .store(in: &bag)

        player.$isPlaying
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self, let player = self.player else { return }
                self.sync(player: player, force: false)
            }
            .store(in: &bag)
    }

    // MARK: - 同步

    private func sync(player: AudioPlayerManager, force: Bool) {
        guard let song = player.currentSong else {
            end()
            return
        }

        let state = makeState(song: song, player: player)
        let changedSong = currentSongID != song.id

        guard force || changedSong else {
            update(state: state)
            return
        }

        currentSongID = song.id
        if changedSong { end() }
        start(song: song, state: state)
    }

    private func makeState(song: Song, player: AudioPlayerManager) -> PlaybackActivityContent {
        PlaybackActivityContent(
            title: song.title,
            artist: song.artist,
            isPlaying: player.isPlaying,
            startedAt: Date().addingTimeInterval(-player.elapsed),
            duration: max(1, player.duration),
            coverHex: hexValue(of: song.cover.first),
            symbol: song.symbol
        )
    }

    private func hexValue(of color: Color?) -> UInt32 {
        guard let color else { return 0x3BE87B }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (UInt32(max(0, min(255, red * 255))) << 16)
             | (UInt32(max(0, min(255, green * 255))) << 8)
             | UInt32(max(0, min(255, blue * 255)))
    }

    // MARK: - 生命周期

    private func start(song: Song, state: PlaybackActivityContent) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // 同一个 songID 已经有活动就不重复开
        if let existing = activity, existing.attributes.songID == song.id {
            update(state: state)
            return
        }

        do {
            activity = try Activity.request(
                attributes: PlaybackActivityAttributes(songID: song.id),
                content: .init(state: state, staleDate: nil),
                pushType: nil
            )
        } catch {
            print("[LiveActivity] start failed:", error.localizedDescription)
        }
    }

    private func update(state: PlaybackActivityContent) {
        guard let activity else { return }
        Task {
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    private func end() {
        guard let activity else { return }
        self.activity = nil
        currentSongID = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// 用户主动"结束"全部活动（设置里用得到）
    func endAll() {
        end()
        Task {
            for item in Activity<PlaybackActivityAttributes>.activities {
                await item.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
