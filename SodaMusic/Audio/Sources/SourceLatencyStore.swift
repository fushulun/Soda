//
//  SourceLatencyStore.swift
//  每个音源的实测毫秒数（"检测延迟"测出来的），用来决定解析顺序
//
//  规则和 Coda 一致：测到的排前面、按毫秒从小到大；没测过的保持原顺序排在后面。
//

import Foundation
import Combine

@MainActor
final class SourceLatencyStore: ObservableObject {

    static let shared = SourceLatencyStore()

    /// sourceID → 毫秒
    @Published private(set) var samples: [String: Int] = [:]

    private let key = "soda.sourceLatency.v1"

    private init() { load() }

    func record(_ sourceID: String, milliseconds: Int) {
        guard milliseconds >= 0 else { return }
        samples[sourceID] = milliseconds
        persist()
    }

    func clear(_ sourceID: String) {
        samples.removeValue(forKey: sourceID)
        persist()
    }

    func reset() {
        samples = [:]
        persist()
    }

    /// 排序权重：测过的用实测值，没测过的固定在最后
    func weight(_ sourceID: String) -> Int {
        samples[sourceID] ?? Int.max
    }

    private func persist() {
        UserDefaults.standard.set(samples, forKey: key)
    }

    private func load() {
        guard let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] else { return }
        samples = saved
    }
}

/// 失败记忆：某音源在某首某档位上"确认没有"，10 分钟内不再问
/// （Coda 同一套：确定 miss 才记，超时/网络不记）
actor SourceFailureMemory {

    static let shared = SourceFailureMemory()
    static let lifetime: TimeInterval = 10 * 60

    private var marks: [String: Date] = [:]

    private func key(_ sourceID: String, _ songID: String, _ quality: AudioQuality) -> String {
        "\(sourceID)|\(songID)|\(quality.rawValue)"
    }

    func remembers(_ sourceID: String, _ songID: String, _ quality: AudioQuality) -> Bool {
        let k = key(sourceID, songID, quality)
        guard let markedAt = marks[k] else { return false }
        if Date().timeIntervalSince(markedAt) > Self.lifetime {
            marks.removeValue(forKey: k)
            return false
        }
        return true
    }

    func remember(_ sourceID: String, _ songID: String, _ quality: AudioQuality) {
        marks[key(sourceID, songID, quality)] = Date()
    }

    /// 手动"重新解析"时清掉，别让记忆挡住重试
    func forget(songID: String) {
        marks = marks.filter { !$0.key.contains("|\(songID)|") }
    }

    func clear() {
        marks.removeAll()
    }
}
