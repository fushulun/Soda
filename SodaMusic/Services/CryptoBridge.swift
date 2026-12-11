//
//  CryptoBridge.swift
//  给 JS 插件补的加密能力（CommonCrypto 实现，由 JS 侧的 crypto-js 垫片包装）
//
//  为什么不用纯 JS：AES 手写容易和真 crypto-js 有偏差，签名算错是静默失败，排查成本极高。
//

import Foundation
import CommonCrypto

enum CryptoBridge {

    // MARK: 摘要

    static func md5(_ text: String) -> String {
        digest(text, length: Int(CC_MD5_DIGEST_LENGTH)) { ptr, len, out in
            CC_MD5(ptr, CC_LONG(len), out)
        }
    }

    static func sha1(_ text: String) -> String {
        digest(text, length: Int(CC_SHA1_DIGEST_LENGTH)) { ptr, len, out in
            CC_SHA1(ptr, CC_LONG(len), out)
        }
    }

    static func sha256(_ text: String) -> String {
        digest(text, length: Int(CC_SHA256_DIGEST_LENGTH)) { ptr, len, out in
            CC_SHA256(ptr, CC_LONG(len), out)
        }
    }

    private static func digest(_ text: String,
                               length: Int,
                               _ body: (UnsafeRawPointer, Int, UnsafeMutablePointer<UInt8>) -> Void) -> String {
        var out = [UInt8](repeating: 0, count: length)
        let bytes = Array(text.utf8)

        out.withUnsafeMutableBufferPointer { outBuffer in
            guard let outBase = outBuffer.baseAddress else { return }
            if bytes.isEmpty {
                // 空串也要算一次摘要
                var empty: UInt8 = 0
                withUnsafePointer(to: &empty) { pointer in
                    pointer.withMemoryRebound(to: UInt8.self, capacity: 1) { rebound in
                        body(UnsafeRawPointer(rebound), 0, outBase)
                    }
                }
            } else {
                bytes.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    body(base, bytes.count, outBase)
                }
            }
        }

        return out.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: AES

    /// data / key / iv 都是 Base64，返回也是 Base64
    static func aes(dataB64: String,
                    keyB64: String,
                    ivB64: String?,
                    decrypt: Bool,
                    mode: String,
                    pkcs7: Bool) -> String? {

        guard let data = Data(base64Encoded: dataB64),
              let key = Data(base64Encoded: keyB64) else { return nil }

        var options = CCOptions(0)
        if mode.lowercased() == "ecb" { options |= CCOptions(kCCOptionECBMode) }
        if pkcs7 { options |= CCOptions(kCCOptionPKCS7Padding) }

        let keyBytes = [UInt8](key)
        let dataBytes = [UInt8](data)
        let ivBytes = ivB64.flatMap { Data(base64Encoded: $0) }.map { [UInt8]($0) } ?? []

        var out = [UInt8](repeating: 0, count: dataBytes.count + kCCBlockSizeAES128)
        var outLength = 0

        func run(_ ivPointer: UnsafeRawPointer?) -> CCCryptorStatus {
            CCCrypt(
                CCOperation(decrypt ? kCCDecrypt : kCCEncrypt),
                CCAlgorithm(kCCAlgorithmAES),
                options,
                keyBytes,
                keyBytes.count,
                ivPointer,
                dataBytes,
                dataBytes.count,
                &out,
                out.count,
                &outLength
            )
        }

        let status: CCCryptorStatus
        if ivBytes.isEmpty {
            status = run(nil)
        } else {
            status = ivBytes.withUnsafeBufferPointer { buffer in
                run(buffer.baseAddress.map { UnsafeRawPointer($0) })
            }
        }

        guard status == kCCSuccess else { return nil }
        return Data(out.prefix(outLength)).base64EncodedString()
    }
}
