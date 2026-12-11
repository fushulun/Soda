//
//  LyricsParser.swift
//  LRC 解析：普通行级 + 增强逐字（<mm:ss.xx>）+ 一行多标签 + [offset:]
//
//  普通格式：
//    [00:12.34]把汽水摇成一场小雨
//  增强格式（A2 扩展，逐字）：
//    [00:12.34]<00:12.34>把<00:12.78>汽<00:13.10>水...
//

import Foundation

enum LyricsParser {

    // MARK: - 入口

    /// 解析 LRC 文本。没有逐字标签的行会自动按字数把时长摊开。
    static func parse(_ text: String) -> [LyricLine] {
        var offset: TimeInterval = 0
        var result: [LyricLine] = []

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            // 元信息行：[ti:] [ar:] [al:] [by:] [offset:]
            if let meta = parseMeta(line) {
                if meta.key == "offset", let value = Double(meta.value) {
                    offset = value / 1000   // 毫秒 → 秒
                }
                continue
            }

            // 一行可以挂多个时间标签：[00:10.00][01:20.00]同一句
            var times: [TimeInterval] = []
            var cursor = line.startIndex

            while cursor < line.endIndex, line[cursor] == "[" {
                guard let close = line[cursor...].firstIndex(of: "]") else { break }
                let inner = String(line[line.index(after: cursor)..<close])
                guard let seconds = parseTime(inner) else { break }
                times.append(seconds)
                cursor = line.index(after: close)
            }

            guard !times.isEmpty else { continue }

            let body = String(line[cursor...]).trimmingCharacters(in: .whitespaces)
            let base = times[0] + offset
            let (plain, words) = parseWords(body, base: base)

            for time in times {
                let shift = (time + offset) - base
                let shifted = words.map { LyricWord(text: $0.text, time: $0.time + shift) }
                result.append(LyricLine(time: time + offset, text: plain, words: shifted))
            }
        }

        result.sort { $0.time < $1.time }

        // 没写逐字标签的行：按字均分这一句的时长
        for index in result.indices where result[index].words.isEmpty {
            let start = result[index].time
            let end = index + 1 < result.count ? result[index + 1].time : start + 5
            result[index].words = distribute(result[index].text,
                                             from: start,
                                             span: max(0.6, end - start))
        }

        return result
    }

    // MARK: - 逐字推导

    /// 中文按字切、英文按词切，按 token 数均分时长（留 12% 换气）
    static func distribute(_ text: String, from start: TimeInterval, span: TimeInterval) -> [LyricWord] {
        guard !text.isEmpty else { return [] }

        var tokens: [String] = []
        var latin = ""
        for ch in text {
            if ch.isASCII, ch != " " {
                latin.append(ch)
            } else {
                if !latin.isEmpty { tokens.append(latin); latin = "" }
                tokens.append(String(ch))
            }
        }
        if !latin.isEmpty { tokens.append(latin) }

        let singable = tokens.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !singable.isEmpty else { return [] }

        let per = (span * 0.88) / Double(singable.count)
        var cursor = start
        var result: [LyricWord] = []

        for token in tokens {
            if token.trimmingCharacters(in: .whitespaces).isEmpty {
                result.append(LyricWord(text: token, time: cursor))
                continue
            }
            result.append(LyricWord(text: token, time: cursor))
            cursor += per
        }
        return result
    }

    // MARK: - 内部

    private static func parseMeta(_ line: String) -> (key: String, value: String)? {
        guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { return nil }
        let inner = String(line[line.index(after: line.startIndex)..<close])
        guard let colon = inner.firstIndex(of: ":") else { return nil }
        let key = String(inner[inner.startIndex..<colon]).lowercased()
        let value = String(inner[inner.index(after: colon)...])
        // [00:12.34] 这种是时间标签，不是元信息
        guard Double(key) == nil else { return nil }
        return (key, value)
    }

    /// "00:12.34" / "01:02" / "00:12,3" → 秒
    private static func parseTime(_ raw: String) -> TimeInterval? {
        let parts = raw.replacingOccurrences(of: ",", with: ".")
            .split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let minutes = Double(parts[0]),
              let seconds = Double(parts[1]) else { return nil }
        return minutes * 60 + seconds
    }

    /// 拆出 <mm:ss.xx> 逐字标签；没有标签就返回原文 + 空 words
    private static func parseWords(_ body: String, base: TimeInterval) -> (String, [LyricWord]) {
        guard body.contains("<") else { return (body, []) }

        var words: [LyricWord] = []
        var plain = ""
        var buffer = ""
        var pendingTime: TimeInterval? = nil
        var index = body.startIndex

        while index < body.endIndex {
            if body[index] == "<", let close = body[index...].firstIndex(of: ">") {
                let inner = String(body[body.index(after: index)..<close])
                if let time = parseTime(inner) {
                    if !buffer.isEmpty {
                        // 有 pendingTime 就带时间戳，没有就当纯文本
                        let stamp = pendingTime ?? base
                        words.append(LyricWord(text: buffer, time: stamp))
                        plain += buffer
                        buffer = ""
                    }
                    pendingTime = time
                    index = body.index(after: close)
                    continue
                }
            }
            buffer.append(body[index])
            index = body.index(after: index)
        }

        if !buffer.isEmpty {
            let stamp = pendingTime ?? base
            words.append(LyricWord(text: buffer, time: stamp))
            plain += buffer
        }

        // 一个标签都没解析出来 → 当作普通行
        if words.count <= 1 { return (plain, []) }
        return (plain, words)
    }
}
