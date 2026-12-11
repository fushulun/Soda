//
//  WordLyricConverter.swift
//  把插件的「逐字歌词」数组转成增强 LRC（<mm:ss.xx>）
//
//  这样下游完全不用改：LyricsParser 本来就支持逐字标签，
//  KaraokeLine 直接按 token 时间戳高亮。
//

import Foundation

enum WordLyricConverter {

    private struct Entry {
        var start: Double   // 秒
        var end: Double
        var text: String
    }

    /// raw 可能是：
    ///   [{ start, end, text }] / [[start, end, text]] / { lyric: [...] }
    static func enhancedLRC(from raw: Any?) -> String? {
        guard let entries = normalize(raw), !entries.isEmpty else { return nil }

        // 时间单位归一：有的插件给毫秒
        let maxTime = entries.map { $0.start }.max() ?? 0
        let scale: Double = maxTime > 1000 ? 0.001 : 1.0

        var lines: [[Entry]] = []
        var current: [Entry] = []
        var prevEnd: Double = -1
        var currentChars = 0

        for raw in entries {
            var entry = raw
            entry.start *= scale
            entry.end *= scale
            entry.text = entry.text.replacingOccurrences(of: "<", with: "")
                                    .replacingOccurrences(of: ">", with: "")

            let gap = entry.start - prevEnd
            let wraps = entry.text.contains("\n")
            let tooLong = currentChars >= 16

            if !current.isEmpty && (gap > 0.8 || tooLong || wraps) {
                lines.append(current)
                current = []
                currentChars = 0
            }

            current.append(entry)
            currentChars += entry.text.count
            prevEnd = max(prevEnd, entry.end)
        }
        if !current.isEmpty { lines.append(current) }

        var output = ""
        for line in lines {
            guard let first = line.first else { continue }
            output += "[" + timeTag(first.start) + "]"
            for word in line {
                output += "<" + timeTag(word.start) + ">" + word.text
            }
            output += "\n"
        }
        return output.isEmpty ? nil : output
    }

    // MARK: 内部

    private static func timeTag(_ seconds: Double) -> String {
        let total = max(0, seconds)
        let minutes = Int(total) / 60
        let rest = total - Double(minutes * 60)
        return String(format: "%02d:%05.2f", minutes, rest)
    }

    private static func normalize(_ raw: Any?) -> [Entry]? {
        var list: [Any]?

        if let array = raw as? [Any] {
            list = array
        } else if let dict = raw as? [String: Any] {
            list = (dict["lyric"] as? [Any]) ?? (dict["data"] as? [Any]) ?? (dict["lines"] as? [Any])
        }
        guard let items = list else { return nil }

        var entries: [Entry] = []
        for item in items {
            if let dict = item as? [String: Any] {
                let text = (dict["text"] as? String) ?? (dict["word"] as? String) ?? ""
                guard !text.isEmpty else { continue }
                let start = number(dict["start"] ?? dict["time"] ?? dict["t"]) ?? 0
                let end = number(dict["end"] ?? dict["stop"] ?? dict["e"]) ?? start
                entries.append(Entry(start: start, end: max(end, start), text: text))
            } else if let arr = item as? [Any], arr.count >= 2 {
                guard let text = arr.last as? String, !text.isEmpty else { continue }
                let start = number(arr[0]) ?? 0
                let end = arr.count >= 3 ? (number(arr[1]) ?? start) : start
                entries.append(Entry(start: start, end: max(end, start), text: text))
            } else if let text = item as? String, !text.isEmpty {
                entries.append(Entry(start: 0, end: 0, text: text))
            }
        }
        return entries.isEmpty ? nil : entries
    }

    private static func number(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }
}
