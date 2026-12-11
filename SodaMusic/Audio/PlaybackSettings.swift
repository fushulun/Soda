//
//  PlaybackSettings.swift
//  播放偏好：音质 / 仅 Wi-Fi 下载 / 网络状态
//

import Foundation
import Combine
import Network
import AVFAudio

enum AudioQuality: String, CaseIterable, Identifiable {
    case k128, k320, flac

    var id: String { rawValue }

    var title: String {
        switch self {
        case .k128: return "标准 128k"
        case .k320: return "高品质 320k"
        case .flac: return "无损 FLAC"
        }
    }

    var shortName: String {
        switch self {
        case .k128: return "128k"
        case .k320: return "320k"
        case .flac: return "FLAC"
        }
    }

    /// 洛雪 LX 协议用的 code
    var lxCode: String { rawValue }

    /// MusicFree 插件用的是 low/standard/high/super 这套
    var musicFreeCode: String {
        switch self {
        case .k128: return "low"
        case .k320: return "high"
        case .flac: return "super"
        }
    }
}

enum AudioMixMode: String, CaseIterable, Identifiable {
    case exclusive, mix, duck

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exclusive: return "独占"
        case .mix:       return "与其他应用同时播放"
        case .duck:      return "降低其他应用音量"
        }
    }

    var detail: String {
        switch self {
        case .exclusive: return "播放时其他 App 的声音会被打断"
        case .mix:       return "两边同时出声，谁都不让"
        case .duck:      return "其他 App 音量自动压小，我们结束后恢复"
        }
    }

    var sessionOptions: AVAudioSession.CategoryOptions {
        switch self {
        case .exclusive: return []
        case .mix:       return [.mixWithOthers]
        case .duck:      return [.duckOthers]
        }
    }
}

@MainActor
final class PlaybackSettings: ObservableObject {

    static let shared = PlaybackSettings()

    @Published private(set) var quality: AudioQuality = .k320
    @Published private(set) var wifiOnlyDownload: Bool = false
    /// 接上蓝牙/外接设备时自动亮歌词
    @Published private(set) var autoLyricOnExternal: Bool = true
    /// 解析出的直链先探测一遍，试听片段直接判死（默认开）
    @Published private(set) var filterTrialLinks: Bool = true
    /// 音频会话：独占 / 混音 / 压低别人
    @Published private(set) var mixMode: AudioMixMode = .exclusive

    /// 混音模式变了：播放器要重配 AVAudioSession
    var onMixModeChanged: (() -> Void)?
    @Published private(set) var isWiFi: Bool = true

    private let key = "soda.playbackSettings.v1"
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "soda.network.monitor")

    private struct Snapshot: Codable {
        var quality: String
        var wifiOnly: Bool
        var autoLyric: Bool?
        var mixMode: String?
        var filterTrial: Bool?
    }

    private init() {
        load()
        startMonitor()
    }

    // MARK: 设置

    func setQuality(_ value: AudioQuality) {
        quality = value
        persist()
    }

    func setWiFiOnly(_ value: Bool) {
        wifiOnlyDownload = value
        persist()
    }

    func setMixMode(_ value: AudioMixMode) {
        guard mixMode != value else { return }
        mixMode = value
        persist()
        onMixModeChanged?()
    }

    func setFilterTrialLinks(_ value: Bool) {
        filterTrialLinks = value
        persist()
    }

    func setAutoLyricOnExternal(_ value: Bool) {
        autoLyricOnExternal = value
        persist()
    }

    /// 下载该不该被拦住（只对"仅 Wi-Fi"生效）
    var blocksDownloadNow: Bool {
        wifiOnlyDownload && !isWiFi
    }

    // MARK: 网络

    private func startMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.status == .satisfied && path.usesInterfaceType(.wifi)
            Task { @MainActor in self?.isWiFi = wifi }
        }
        monitor.start(queue: queue)
    }

    // MARK: 持久化

    private func persist() {
        let snapshot = Snapshot(quality: quality.rawValue,
                                wifiOnly: wifiOnlyDownload,
                                autoLyric: autoLyricOnExternal,
                                mixMode: mixMode.rawValue,
                                filterTrial: filterTrialLinks)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        quality = AudioQuality(rawValue: snapshot.quality) ?? .k320
        wifiOnlyDownload = snapshot.wifiOnly
        autoLyricOnExternal = snapshot.autoLyric ?? true
        mixMode = AudioMixMode(rawValue: snapshot.mixMode ?? "") ?? .exclusive
        filterTrialLinks = snapshot.filterTrial ?? true
    }
}
