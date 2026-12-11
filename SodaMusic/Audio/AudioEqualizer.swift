//
//  AudioEqualizer.swift
//  音效：5 段均衡器（MTAudioProcessingTap + 双二阶滤波器）
//
//  为什么走 tap 而不是 AVAudioEngine：
//  播放器是 AVPlayer（要接远程直链），换引擎意味着整条链路重写；
//  MTAudioProcessingTap 挂在 AVPlayerItem 的 audioMix 上，可以原地处理 PCM。
//
//  处理的是 Float32：非交错时一个 buffer 一个声道，交错时一个 buffer 多声道，两种都兼容。
//

import Foundation
import AVFoundation
import Accelerate

// MARK: - 双二阶滤波器

struct BiquadCoefficients {
    var b0: Double = 1
    var b1: Double = 0
    var b2: Double = 0
    var a1: Double = 0
    var a2: Double = 0

    /// RBJ cookbook 的 peaking EQ
    static func peaking(freq: Double, q: Double, gainDB: Double, sampleRate: Double) -> BiquadCoefficients {
        let clamped = min(max(freq, 20), sampleRate * 0.45)
        let A = pow(10, gainDB / 40)
        let w0 = 2 * Double.pi * clamped / sampleRate
        let alpha = sin(w0) / (2 * max(0.1, q))
        let cosw = cos(w0)

        let b0 = 1 + alpha * A
        let b1 = -2 * cosw
        let b2 = 1 - alpha * A
        let a0 = 1 + alpha / A
        let a1 = -2 * cosw
        let a2 = 1 - alpha / A

        return BiquadCoefficients(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }
}

struct BiquadState {
    var z1: Double = 0
    var z2: Double = 0

    mutating func process(_ x: Double, _ c: BiquadCoefficients) -> Double {
        let y = c.b0 * x + z1
        z1 = c.b1 * x - c.a1 * y + z2
        z2 = c.b2 * x - c.a2 * y
        return y
    }
}

// MARK: - 预设

enum EQPreset: String, CaseIterable, Identifiable {
    case flat, pop, rock, classical, vocal, bass, night

    var id: String { rawValue }

    var name: String {
        switch self {
        case .flat:      return "原声"
        case .pop:       return "流行"
        case .rock:      return "摇滚"
        case .classical: return "古典"
        case .vocal:     return "人声"
        case .bass:      return "低音"
        case .night:     return "夜间"
        }
    }

    /// 五个频段（60 / 230 / 910 / 3.6k / 14k）的增益，单位 dB
    var gains: [Double] {
        switch self {
        case .flat:      return [0, 0, 0, 0, 0]
        case .pop:       return [1.5, 2.5, 1.0, -0.5, 1.0]
        case .rock:      return [3.0, 1.5, -1.0, 2.0, 3.0]
        case .classical: return [2.0, 1.0, 0, 1.5, 2.5]
        case .vocal:     return [-2.0, 0, 3.5, 2.5, 0.5]
        case .bass:      return [5.5, 4.0, 0.5, -0.5, 0]
        case .night:     return [-1.0, 0.5, 2.0, 1.0, -1.5]
        }
    }
}

let EQBandFrequencies: [Double] = [60, 230, 910, 3600, 14000]
let EQBandLabels: [String] = ["60", "230", "910", "3.6k", "14k"]
private let EQBandQ: [Double] = [0.7, 0.9, 1.0, 1.2, 1.4]

// MARK: - Tap 数据盒

final class EQTapBox {

    var gains: [Double] = [0, 0, 0, 0, 0]
    private var coefficients: [BiquadCoefficients] = []
    private var states: [[BiquadState]] = []
    private var sampleRate: Double = 44100
    private var channelCount: Int = 2
    private var bypass = false

    /// 只处理 dB 不为 0 的频段，省算力
    private var activeBands: [Int] = []

    func configure(sampleRate: Double, channels: Int) {
        self.sampleRate = sampleRate > 0 ? sampleRate : 44100
        self.channelCount = max(1, min(channels, 8))
        rebuild()
    }

    func set(gains newGains: [Double]) {
        gains = newGains
        rebuild()
    }

    private func rebuild() {
        bypass = gains.allSatisfy { abs($0) < 0.05 }
        activeBands = gains.indices.filter { abs(gains[$0]) >= 0.05 }

        coefficients = EQBandFrequencies.enumerated().map { index, freq in
            BiquadCoefficients.peaking(freq: freq, q: EQBandQ[index],
                                       gainDB: gains[index], sampleRate: sampleRate)
        }
        states = Array(repeating: Array(repeating: BiquadState(), count: channelCount),
                       count: EQBandFrequencies.count)
    }

    func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        guard !bypass, !activeBands.isEmpty, !states.isEmpty else { return }

        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        let channels = max(1, channelCount)
        let nonInterleaved = buffers.count > 1

        for (bufferIndex, buffer) in buffers.enumerated() {
            guard let raw = buffer.mData else { continue }
            let samples = raw.assumingMemoryBound(to: Float.self)
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            guard count > 0 else { continue }

            if nonInterleaved {
                let ch = min(bufferIndex, channels - 1)
                for i in 0..<count {
                    var value = Double(samples[i])
                    for band in activeBands {
                        value = states[band][ch].process(value, coefficients[band])
                    }
                    samples[i] = Float(max(-1, min(1, value)))
                }
            } else {
                var index = 0
                let framesHere = count / channels
                for _ in 0..<framesHere {
                    for ch in 0..<channels where index < count {
                        var value = Double(samples[index])
                        for band in activeBands {
                            value = states[band][ch].process(value, coefficients[band])
                        }
                        samples[index] = Float(max(-1, min(1, value)))
                        index += 1
                    }
                }
            }
        }
    }
}

// MARK: - Tap 回调

enum EQTap {

    static func make(box: EQTapBox) -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passUnretained(box).toOpaque(),
            init: tapInit,
            finalize: tapFinalize,
            prepare: tapPrepare,
            unprepare: tapUnprepare,
            process: tapProcess
        )

        var tap: Unmanaged<MTAudioProcessingTap>?
        let status = MTAudioProcessingTapCreate(kCFAllocatorDefault,
                                                &callbacks,
                                                kMTAudioProcessingTapCreationFlag_PostEffects,
                                                &tap)
        guard status == noErr else { return nil }
        return tap?.takeRetainedValue()
    }

    private static func box(_ tap: MTAudioProcessingTap) -> EQTapBox? {
        guard let storage = MTAudioProcessingTapGetStorage(tap) else { return nil }
        return Unmanaged<EQTapBox>.fromOpaque(storage).takeUnretainedValue()
    }

    private static let tapInit: MTAudioProcessingTapInitCallback = { _, clientInfo, storageOut in
        storageOut.pointee = clientInfo
    }

    private static let tapFinalize: MTAudioProcessingTapFinalizeCallback = { _ in }

    private static let tapPrepare: MTAudioProcessingTapPrepareCallback = { tap, _, format in
        let description = format.pointee
        box(tap)?.configure(sampleRate: description.mSampleRate,
                            channels: Int(description.mChannelsPerFrame))
    }

    private static let tapUnprepare: MTAudioProcessingTapUnprepareCallback = { _ in }

    private static let tapProcess: MTAudioProcessingTapProcessCallback = {
        tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in

        let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut,
                                                        flagsOut, nil, numberFramesOut)
        guard status == noErr else { return }
        box(tap)?.process(bufferList: bufferListInOut, frames: Int(numberFramesOut.pointee))
    }
}
