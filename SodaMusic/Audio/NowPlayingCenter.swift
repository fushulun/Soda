//
//  NowPlayingCenter.swift
//  锁屏 / 控制中心 / 耳机线控
//
//  做的事：
//   1. 把当前歌曲写进 MPNowPlayingInfoCenter（标题 / 歌手 / 时长 / 进度 / 封面）
//   2. 接管 MPRemoteCommandCenter 的播放暂停、上一首下一首、进度拖动
//   3. 封面没有图片时，用 ImageRenderer 把 CoverArt 渲染成 UIImage 当锁屏封面
//

import Foundation
import MediaPlayer
import SwiftUI
import UIKit
import Combine

@MainActor
final class NowPlayingCenter {

    static let shared = NowPlayingCenter()

    private weak var player: AudioPlayerManager?
    private var bag = Set<AnyCancellable>()
    private var artworkCache: [String: MPMediaItemArtwork] = [:]

    private init() {
        setupRemoteCommands()
    }

    // MARK: - 绑定

    func bind(to player: AudioPlayerManager) {
        guard self.player == nil else { return }
        self.player = player

        player.$currentSong
            .sink { [weak self] _ in self?.refreshAll() }
            .store(in: &bag)

        player.$isPlaying
            .sink { [weak self] _ in self?.refreshPlaybackState() }
            .store(in: &bag)

        // elapsed 每 0.25s 变一次，锁屏只需要秒级精度
        player.$elapsed
            .map { Int($0) }
            .removeDuplicates()
            .sink { [weak self] _ in self?.refreshElapsed() }
            .store(in: &bag)

        refreshAll()
    }

    // MARK: - 远端指令

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.resume() }
            return .success
        }

        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.toggle() }
            return .success
        }

        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.next() }
            return .success
        }

        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.previous() }
            return .success
        }

        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let target = e.positionTime
            Task { @MainActor in
                guard let p = self?.player, p.duration > 0 else { return }
                p.seek(toFraction: target / p.duration)
            }
            return .success
        }

        // 不需要的按钮直接关掉，避免控制中心出现"快进 15 秒"这种没有语义的键
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
    }

    // MARK: - 刷新

    private func refreshAll() {
        refreshMetadata()
        refreshPlaybackState()
    }

    private func refreshMetadata() {
        guard let player, let song = player.currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: player.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]

        if let art = artwork(for: song) {
            info[MPMediaItemPropertyArtwork] = art
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func refreshPlaybackState() {
        guard let player, player.currentSong != nil else { return }
        MPNowPlayingInfoCenter.default().playbackState = player.isPlaying ? .playing : .paused
        rewritePlaybackFields()
    }

    private func refreshElapsed() {
        rewritePlaybackFields()
    }

    /// 只改会被频繁更新的三个字段，避免每次都重建整个字典
    private func rewritePlaybackFields() {
        guard let player, player.currentSong != nil else { return }
        guard var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else {
            refreshMetadata()
            return
        }
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = player.elapsed
        info[MPNowPlayingInfoPropertyPlaybackRate] = player.isPlaying ? 1.0 : 0.0
        info[MPMediaItemPropertyPlaybackDuration] = player.duration
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: - 封面

    private func artwork(for song: Song) -> MPMediaItemArtwork? {
        if let cached = artworkCache[song.id] { return cached }

        let renderer = ImageRenderer(
            content: CoverArt(song: song, size: 512, corner: 0, showSymbol: true)
                .frame(width: 512, height: 512)
        )
        renderer.scale = 1

        guard let image = renderer.uiImage else { return nil }
        let art = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        artworkCache[song.id] = art
        return art
    }
}
