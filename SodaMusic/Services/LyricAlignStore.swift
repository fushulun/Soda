//
//  LyricAlignStore.swift
//  按行对齐的结果：每首歌存一份「每句的新时间」
//
//  和 LyricOffsetStore 的关系：
//   · 整首偏移（offset）是粗调，随时可改；
//   · 逐行对齐是细调，一次性算出来，可以清除重算。
//  两者叠加：最终时间 = 对齐时间 + offset。
//

import Foundation
import Combine

@MainActor
final class LyricAlignStore: ObservableObject {

    static let shared = LyricAlignStore()

    struct Record: Codable {
        var times: [Double]
        var createdAt: Double
        var lineCount: Int
    }

    @Published private var records: [String: Record] = [:]

    private let key = "soda.lyricAlign.v1"

    private init() { load() }

    func record(for songID: String) -> Record? { records[songID] }

    func times(for songID: String, lineCount: Int) -> [Double]? {
        guard let record = records[songID], record.lineCount == lineCount else { return nil }
        return record.times
    }

    func hasAlignment(_ songID: String) -> Bool { records[songID] != nil }

    func save(_ songID: String, times: [Double]) {
        records[songID] = Record(times: times,
                                 createdAt: Date().timeIntervalSince1970,
                                 lineCount: times.count)
        persist()
    }

    func clear(_ songID: String) {
        records.removeValue(forKey: songID)
        persist()
    }

    func clearAll() {
        records.removeAll()
        persist()
    }

    /// 生成展示用的一句：已对齐 42 句 · 平均 0.34s
    func summaryText(for songID: String) -> String? {
        guard let record = records[songID] else { return nil }
        return "已按行对齐 \(record.lineCount) 句"
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: Record].self, from: data) else { return }
        records = saved
    }
}
