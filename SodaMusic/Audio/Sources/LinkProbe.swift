//
//  LinkProbe.swift
//  直链探测：先用 Range 拿几十个字节，判格式、估码率、挡掉试听片段
//
//  为什么需要：音源脚本经常返回"试听版"链接而不报错——放 30 秒就断，
//  看起来像播放器坏了。这里用「总字节数 ÷ 时长」估码率，太低的直接判死。
//

import Foundation

struct LinkProbeResult: Sendable {
    let url: URL
    /// 服务器报的总字节数（Content-Range / Content-Length 给的时候才有）
    let byteCount: Double?
    /// 估算码率（kbps）
    let bitrateKbps: Int?
    /// 从文件头判出来的真实档位
    let quality: AudioQuality?
    /// 判定为试听/残缺
    let isTrial: Bool
}

enum LinkProbe {

    /// 低于这个码率就当试听片段（正常音乐最低也有 48k）
    static let minimumBitrateKbps = 48

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 6
        return URLSession(configuration: configuration)
    }()

    static func probe(_ url: URL, durationSeconds: Double) async -> LinkProbeResult? {
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("bytes=0-41", forHTTPHeaderField: "Range")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        guard let (bytes, response) = try? await session.bytes(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }

        var header = Data()
        do {
            for try await byte in bytes {
                header.append(byte)
                if header.count >= 42 { break }
            }
        } catch {
            return nil
        }

        var total: Double?
        if http.statusCode == 206,
           let range = http.value(forHTTPHeaderField: "Content-Range"),
           let size = range.split(separator: "/").last.flatMap({ Double($0) }) {
            total = size
        } else if http.statusCode == 200, http.expectedContentLength > 0 {
            total = Double(http.expectedContentLength)
        }

        let bitrate = estimateBitrate(byteCount: total, durationSeconds: durationSeconds)
        let quality = sniff(header)

        var isTrial = false
        if let bitrate, bitrate < minimumBitrateKbps { isTrial = true }

        return LinkProbeResult(url: url,
                               byteCount: total,
                               bitrateKbps: bitrate,
                               quality: quality,
                               isTrial: isTrial)
    }

    /// 总字节 × 8 ÷ 时长 ÷ 1000
    private static func estimateBitrate(byteCount: Double?, durationSeconds: Double) -> Int? {
        guard let byteCount, byteCount > 0, durationSeconds > 1 else { return nil }
        let kbps = byteCount * 8 / durationSeconds / 1000
        guard kbps.isFinite, kbps > 0 else { return nil }
        return Int(kbps.rounded())
    }

    /// 只看文件头，够判断"是不是无损"
    private static func sniff(_ header: Data) -> AudioQuality? {
        let bytes = [UInt8](header)
        guard bytes.count >= 4 else { return nil }

        if bytes[0] == 0x66, bytes[1] == 0x4C, bytes[2] == 0x61, bytes[3] == 0x43 {   // "fLaC"
            return .flac
        }
        if bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 {                      // "ID3"
            return nil
        }
        if bytes[0] == 0x4F, bytes[1] == 0x67, bytes[2] == 0x67, bytes[3] == 0x53 {   // "OggS"
            return nil
        }
        return nil
    }

    /// 把探测到的码率翻成档位（判不出就一直 nil，别瞎猜）
    static func quality(from result: LinkProbeResult) -> AudioQuality? {
        if let sniffed = result.quality { return sniffed }
        guard let bitrate = result.bitrateKbps else { return nil }
        if bitrate >= 900 { return .flac }
        if bitrate >= 200 { return .k320 }
        if bitrate >= 48 { return .k128 }
        return nil
    }
}
