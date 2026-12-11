//
//  RemoteSource.swift
//  在线导入：把 URL 上的 .js 抓下来当临时文件，走和"从文件导入"完全一样的流程
//

import Foundation

enum RemoteSource {

    enum Failure: LocalizedError {
        case badURL
        case http(Int)
        case empty
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .badURL:        return "链接不合法，需要 http(s):// 开头"
            case .http(let code): return "下载失败（HTTP \(code)）"
            case .empty:         return "下载回来的文件是空的"
            case .tooLarge:      return "文件太大（超过 8 MB），不像是音源脚本"
            }
        }
    }

    /// 下载到临时目录，返回本地路径；调用方负责用完删
    static func download(_ raw: String) async throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw Failure.badURL
        }

        let (temp, response) = try await URLSession.shared.download(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw Failure.http(http.statusCode)
        }

        let size = (try? FileManager.default.attributesOfItem(atPath: temp.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else { throw Failure.empty }
        guard size < 8 * 1024 * 1024 else { throw Failure.tooLarge }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("source-\(UUID().uuidString).js")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.copyItem(at: temp, to: destination)
        return destination
    }

    static func cleanup(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
