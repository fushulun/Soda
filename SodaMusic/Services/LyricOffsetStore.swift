//
//  LyricOffsetStore.swift
//  歌词时间轴校准：每首歌一份偏移量，存本地
//
//  约定：offset > 0 表示「歌词提前」——判定当前句时用 elapsed + offset。
//  所以觉得歌词慢了半个字，就 +0.1s。
//

import Foundation
import Combine

@MainActor
final class LyricOffsetStore: ObservableObject {

    static let shared = LyricOffsetStore()

    @Published private var offsets: [String: Double] = [:]

    private let key = "soda.lyricOffset.v1"
    private let step: Double = 0.1
    private let limit: Double = 3.0

    private init() { load() }

    func offset(for songID: String) -> Double { offsets[songID] ?? 0 }

    func hasOffset(_ songID: String) -> Bool { abs(offset(for: songID)) >= 0.05 }

    @discardableResult
    func adjust(_ songID: String, by delta: Double) -> Double {
        let next = clamp((offsets[songID] ?? 0) + delta)
        if abs(next) < 0.05 {
            offsets.removeValue(forKey: songID)
        } else {
            offsets[songID] = next
        }
        save()
        return offsets[songID] ?? 0
    }

    func reset(_ songID: String) {
        offsets.removeValue(forKey: songID)
        save()
    }

    func resetAll() {
        offsets.removeAll()
        save()
    }

    /// 人能看清的一行：+0.3s / -1.2s / 0
    func text(for songID: String) -> String {
        let value = offset(for: songID)
        if abs(value) < 0.05 { return "校准" }
        return String(format: "%+.1fs", value)
    }

    private func clamp(_ value: Double) -> Double {
        let stepped = (value / step).rounded() * step
        return min(limit, max(-limit, stepped))
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(offsets) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: Double].self, from: data) else { return }
        offsets = saved
    }
}
