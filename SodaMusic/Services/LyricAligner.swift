//
//  LyricAligner.swift
//  按行自动对齐：从音频里找"起音点"，再把每句歌词吸过去
//
//  思路：
//   1. AVAssetReader 解出 8kHz 单声道 PCM，按 20ms 一帧算 RMS 能量；
//   2. 能量的一阶差分做半波整流 → 平滑 → 自适应阈值峰选，得到起音点（onset）；
//   3. 每句歌词在 ±1.6s 里找候选 onset，用 DP 选一条"整体最顺"的路径：
//        代价 = |onset - 原时间| * 0.9 + 0.55 * |(与上一句的间隔) - 原间隔|
//      平滑项是关键，否则会被鼓点带跑。
//

import Foundation
import AVFoundation

enum LyricAligner {

    struct Outcome {
        var times: [Double]
        var moved: Int
        var averageShift: Double
        var onsetCount: Int
    }

    private static let sampleRate: Double = 8000
    private static let hop = 160                 // 160 / 8000 = 20ms 一帧
    private static let frameDuration = Double(hop) / sampleRate

    // MARK: 入口

    /// 分析音频，返回对齐后的每句时间
    static func align(audioURL: URL, lineTimes: [Double]) throws -> Outcome {
        guard !lineTimes.isEmpty else { throw AlignError.noLyrics }

        let envelope = try energyEnvelope(url: audioURL)
        guard !envelope.isEmpty else { throw AlignError.noAudio }

        let onsets = detectOnsets(envelope: envelope)
        guard onsets.count >= 3 else { throw AlignError.tooFewOnsets }

        guard let aligned = dpAlign(lineTimes: lineTimes, onsets: onsets) else {
            throw AlignError.alignmentFailed
        }

        let shifts = zip(aligned, lineTimes).map { abs($0 - $1) }
        let moved = shifts.filter { $0 > 0.08 }.count
        let average = shifts.reduce(0, +) / Double(shifts.count)

        return Outcome(times: aligned,
                       moved: moved,
                       averageShift: average,
                       onsetCount: onsets.count)
    }

    // MARK: 解码 + 能量

    private static func energyEnvelope(url: URL) throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .audio).first else {
            throw AlignError.noAudio
        }

        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AlignError.noAudio }
        reader.add(output)
        reader.startReading()

        var envelope: [Float] = []
        envelope.reserveCapacity(20000)

        while let sample = output.copyNextSampleBuffer() {
            defer { CMSampleBufferInvalidate(sample) }
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }

            var length = 0
            var pointer: UnsafeMutablePointer<Int8>?
            CMBlockBufferGetDataPointer(block,
                                        atOffset: 0,
                                        lengthAtOffsetOut: nil,
                                        totalLengthOut: &length,
                                        dataPointerOut: &pointer)
            guard let pointer, length >= 2 else { continue }

            let count = length / 2
            pointer.withMemoryRebound(to: Int16.self, capacity: count) { samples in
                var index = 0
                while index < count {
                    let end = min(count, index + hop)
                    var sum = 0.0
                    for k in index..<end {
                        let value = Double(samples[k]) / 32768.0
                        sum += value * value
                    }
                    envelope.append(Float(sqrt(sum / Double(max(1, end - index)))))
                    index = end
                }
            }

            if reader.status == .failed { break }
        }

        return envelope
    }

    // MARK: 起音点

    private static func detectOnsets(envelope: [Float]) -> [Double] {
        guard envelope.count > 8 else { return [] }

        // 一阶差分 + 半波整流
        var novelty = [Float](repeating: 0, count: envelope.count)
        for i in 1..<envelope.count {
            novelty[i] = max(0, envelope[i] - envelope[i - 1])
        }

        // 三点平滑
        var smoothed = [Float](repeating: 0, count: novelty.count)
        for i in 0..<novelty.count {
            var sum: Float = 0
            var n: Float = 0
            for k in (i - 1)...(i + 1) where k >= 0 && k < novelty.count {
                sum += novelty[k]
                n += 1
            }
            smoothed[i] = sum / max(1, n)
        }

        let mean = smoothed.reduce(0, +) / Float(smoothed.count)
        var variance: Float = 0
        for value in smoothed { variance += (value - mean) * (value - mean) }
        let std = sqrt(variance / Float(smoothed.count))
        let threshold = mean + std * 0.9

        var onsets: [Double] = []
        var lastTime = -10.0
        for i in 1..<(smoothed.count - 1) {
            guard smoothed[i] > threshold,
                  smoothed[i] >= smoothed[i - 1],
                  smoothed[i] >= smoothed[i + 1] else { continue }

            let time = Double(i) * frameDuration
            guard time - lastTime >= 0.22 else { continue }
            onsets.append(time)
            lastTime = time
        }
        return onsets
    }

    // MARK: DP 对齐

    private struct Candidate {
        var time: Double
        var penalty: Double
    }

    private static func dpAlign(lineTimes: [Double], onsets: [Double]) -> [Double]? {
        let window = 1.6

        // 每行的候选：附近的 onset + 原位兜底（原位有固定惩罚，能不吸就不吸）
        var candidates: [[Candidate]] = []
        for (index, time) in lineTimes.enumerated() {
            var list: [Candidate] = [Candidate(time: time, penalty: 0.32)]
            let span = index == 0 ? 3.0 : window
            for onset in onsets where abs(onset - time) <= span {
                list.append(Candidate(time: onset, penalty: 0))
            }
            list.sort { $0.time < $1.time }
            candidates.append(list)
        }

        let rows = candidates.count
        var cost = [[Double]](repeating: [Double](repeating: .infinity, count: 0), count: rows)
        var back = [[Int]](repeating: [], count: rows)

        cost[0] = candidates[0].map { candidate in
            candidate.penalty + abs(candidate.time - lineTimes[0]) * 0.9
        }
        back[0] = [Int](repeating: -1, count: candidates[0].count)

        guard rows > 1 else {
            guard let best = cost[0].enumerated().min(by: { $0.element < $1.element }) else { return nil }
            return [candidates[0][best.offset].time]
        }

        for i in 1..<rows {
            let gap = lineTimes[i] - lineTimes[i - 1]
            cost[i] = [Double](repeating: .infinity, count: candidates[i].count)
            back[i] = [Int](repeating: -1, count: candidates[i].count)

            for j in 0..<candidates[i].count {
                let current = candidates[i][j]
                for k in 0..<candidates[i - 1].count {
                    let previous = candidates[i - 1][k]
                    guard cost[i - 1][k].isFinite else { continue }
                    guard current.time > previous.time else { continue }

                    let distance = abs(current.time - lineTimes[i]) * 0.9
                    let spacing = abs((current.time - previous.time) - gap) * 0.55
                    let total = cost[i - 1][k] + distance + spacing + current.penalty

                    if total < cost[i][j] {
                        cost[i][j] = total
                        back[i][j] = k
                    }
                }
            }

            if cost[i].allSatisfy({ !$0.isFinite }) {
                // 这一行没解：退回原位，继续往后
                cost[i] = [Double](repeating: .infinity, count: candidates[i].count)
                back[i] = [Int](repeating: -1, count: candidates[i].count)
                for j in 0..<candidates[i].count where abs(candidates[i][j].time - lineTimes[i]) < 0.01 {
                    cost[i][j] = cost[i - 1].min() ?? 0
                    back[i][j] = cost[i - 1].firstIndex(of: cost[i - 1].min() ?? 0) ?? 0
                }
            }
        }

        guard let lastRow = cost[rows - 1].enumerated().min(by: { $0.element < $1.element }) else {
            return nil
        }

        var result = [Double](repeating: 0, count: rows)
        var j = lastRow.offset
        var i = rows - 1
        result[i] = candidates[i][j].time

        while i > 0 {
            let k = back[i][j]
            guard k >= 0, k < candidates[i - 1].count else { break }
            i -= 1
            j = k
            result[i] = candidates[i][j].time
        }

        // 兜底：单调递增 + 非负
        for index in 1..<result.count where result[index] <= result[index - 1] {
            result[index] = result[index - 1] + 0.05
        }
        return result.map { max(0, $0) }
    }

    enum AlignError: LocalizedError {
        case noLyrics, noAudio, tooFewOnsets, alignmentFailed

        var errorDescription: String? {
            switch self {
            case .noLyrics:        return "这首歌还没有歌词"
            case .noAudio:         return "读不到音频数据"
            case .tooFewOnsets:    return "音频里没找到足够的起音点"
            case .alignmentFailed: return "对齐失败"
            }
        }
    }
}
