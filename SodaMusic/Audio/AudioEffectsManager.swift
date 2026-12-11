//
//  AudioEffectsManager.swift
//  音效设置：开关 / 预设 / 五段增益，负责把 tap 挂到播放器上
//

import Foundation
import AVFoundation
import Combine

@MainActor
final class AudioEffectsManager: ObservableObject {

    static let shared = AudioEffectsManager()

    @Published private(set) var enabled: Bool = false
    @Published private(set) var preset: EQPreset = .flat
    @Published private(set) var gains: [Double] = [0, 0, 0, 0, 0]

    private let box = EQTapBox()
    private let key = "soda.audioEffects.v1"

    /// 由播放器设置：参数变了要重载当前 item 才生效
    var onNeedsReload: (() -> Void)?

    private init() {
        load()
        box.set(gains: enabled ? gains : [0, 0, 0, 0, 0])
    }

    // MARK: - 挂载

    /// 给某个 asset 生成 audioMix（不启用时返回 nil，播放器就不挂 tap）
    func audioMix(for asset: AVAsset) -> AVAudioMix? {
        guard enabled else { return nil }
        guard let track = asset.tracks(withMediaType: .audio).first else { return nil }
        guard let tap = EQTap.make(box: box) else { return nil }

        let parameters = AVMutableAudioMixInputParameters(track: track)
        parameters.audioTapProcessor = tap

        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        return mix
    }

    // MARK: - 操作

    func setEnabled(_ value: Bool) {
        enabled = value
        // 开关要重挂 tap，必须重载 item
        apply(needsReload: true)
    }

    func toggle() {
        setEnabled(!enabled)
    }

    func select(_ newPreset: EQPreset) {
        preset = newPreset
        gains = newPreset.gains
        if newPreset != .flat { enabled = true }
        apply()
    }

    func setGain(_ value: Double, at index: Int) {
        guard gains.indices.contains(index) else { return }
        var next = gains
        next[index] = min(12, max(-12, (value * 2).rounded() / 2))
        gains = next
        preset = .flat
        if !enabled, next.contains(where: { abs($0) > 0.05 }) { enabled = true }
        apply()
    }

    func reset() {
        preset = .flat
        gains = [0, 0, 0, 0, 0]
        apply()
    }

    /// 调增益 / 换预设不需要重载：tap 用的是同一个 box，改系数立刻生效
    private func apply(needsReload: Bool = false) {
        box.set(gains: enabled ? gains : [0, 0, 0, 0, 0])
        persist()
        if needsReload { notifyChanged() }
    }

    var isNeutral: Bool { gains.allSatisfy { abs($0) < 0.05 } }

    private func notifyChanged() {
        onNeedsReload?()
    }

    // MARK: - 持久化

    private struct Snapshot: Codable {
        var enabled: Bool
        var preset: String
        var gains: [Double]
    }

    private func persist() {
        let snapshot = Snapshot(enabled: enabled, preset: preset.rawValue, gains: gains)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        enabled = snapshot.enabled
        preset = EQPreset(rawValue: snapshot.preset) ?? .flat
        if snapshot.gains.count == 5 { gains = snapshot.gains }
    }
}
