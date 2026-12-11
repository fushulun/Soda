//
//  DownloadManager.swift
//  下载管理：串行队列 + 后台 URLSession + 断点续传 + 冷启动复活
//
//  为什么用 delegate 而不是 completionHandler：
//  后台会话在 App 被杀掉后会被系统重新拉起，任务事件是通过 delegate 送回来的，
//  completionHandler 形式的任务接不住。所以这里全部走 URLSessionDownloadDelegate，
//  并且把"待下载 / 进行中"也落盘，冷启动时用 getAllTasks() 对账。
//

import Foundation
import Combine

// MARK: - 状态

enum DownloadState: String, Codable {
    case queued, running, paused, finished, failed

    var label: String {
        switch self {
        case .queued:   return "排队中"
        case .running:  return "下载中"
        case .paused:   return "已暂停"
        case .finished: return "已完成"
        case .failed:   return "失败"
        }
    }
}

struct DownloadItem: Identifiable, Codable, Equatable {
    var id: String          // = song.id
    var title: String
    var artist: String
    var fileName: String?   // 相对 SodaDownloads 目录
    var bytes: Int64
    var state: DownloadState
    var progress: Double
    var createdAt: TimeInterval
    var failure: String? = nil
    /// 源地址（冷启动复活时要用）
    var sourceURL: String? = nil
}

enum DownloadStartResult {
    case needsWiFi
    case started
    case queued
    case resumed
    case alreadyDownloaded
    case downloading
    case noSource
}

// MARK: - 会话代理

/// 后台会话的 delegate：所有回调都在 session 的代理队列上，交给 manager 时再跳主线程
final class DownloadSessionDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {

    let folder: URL
    var onProgress: ((String, Double) -> Void)?
    var onFileReady: ((String, String, Int64) -> Void)?
    var onFinished: ((String, Error?) -> Void)?
    var backgroundCompletion: (() -> Void)?

    init(folder: URL) {
        self.folder = folder
        super.init()
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        let value = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0
        onProgress?(id, value)
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }

        // 临时文件在这个方法返回后就会被删掉，必须当场搬走
        let suggested = downloadTask.response?.suggestedFilename ?? ""
        let ext = (suggested as NSString).pathExtension
        let fileName = id + "." + (ext.isEmpty ? "mp3" : ext)
        let dest = folder.appendingPathComponent(fileName)

        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: location, to: dest)
            let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            onFileReady?(id, fileName, size)
        } catch {
            onFinished?(id, error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription else { return }
        onFinished?(id, error)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let handler = backgroundCompletion
        backgroundCompletion = nil
        DispatchQueue.main.async { handler?() }
    }
}

// MARK: - 管理器

@MainActor
final class DownloadManager: ObservableObject {

    static let shared = DownloadManager()

    @Published private(set) var items: [DownloadItem] = []

    private let folder: URL
    private let session: URLSession
    private let sessionDelegate: DownloadSessionDelegate
    private var tasks: [String: URLSessionDownloadTask] = [:]

    private var pendingQueue: [String] = []
    private var activeID: String?
    private var sources: [String: URL] = [:]
    /// 每首歌下载时要带的请求头（有些 CDN 校验 Referer）
    private var headersByID: [String: [String: String]] = [:]

    private init() {
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SodaDownloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: folder.appendingPathComponent("resume", isDirectory: true),
                                                 withIntermediateDirectories: true)

        let configuration = URLSessionConfiguration.background(withIdentifier: "com.soda.music.downloads")
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = true

        let delegate = DownloadSessionDelegate(folder: folder)
        sessionDelegate = delegate
        session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)

        loadIndex()
        wireDelegate()
        adoptExistingTasks()
    }

    // MARK: 代理接线

    private func wireDelegate() {
        sessionDelegate.onProgress = { [weak self] id, value in
            Task { @MainActor in self?.setProgress(value, for: id) }
        }
        sessionDelegate.onFileReady = { [weak self] id, fileName, size in
            Task { @MainActor in self?.markFinished(id: id, fileName: fileName, bytes: size) }
        }
        sessionDelegate.onFinished = { [weak self] id, error in
            Task { @MainActor in self?.markCompleted(id: id, error: error) }
        }
    }

    /// 冷启动时把还在跑的任务接回来
    private func adoptExistingTasks() {
        session.getAllTasks { [weak self] tasks in
            let live = Set(tasks.compactMap { $0.taskDescription })
            var progressByID: [String: Double] = [:]
            for task in tasks {
                if let id = task.taskDescription { progressByID[id] = task.progress.fractionCompleted }
            }

            Task { @MainActor in
                guard let self else { return }

                for index in self.items.indices {
                    let item = self.items[index]
                    switch item.state {
                    case .running:
                        if live.contains(item.id) {
                            // 系统还在下，事件会通过 delegate 送回来
                            if let match = tasks.first(where: { $0.taskDescription == item.id }) as? URLSessionDownloadTask {
                                self.tasks[item.id] = match
                            }
                            self.items[index].progress = max(item.progress, progressByID[item.id] ?? 0)
                        } else {
                            // 任务没了：重新排队
                            self.items[index].state = .queued
                            if let raw = item.sourceURL, let url = URL(string: raw) {
                                self.sources[item.id] = url
                            }
                            if !self.pendingQueue.contains(item.id) { self.pendingQueue.append(item.id) }
                        }
                    case .queued:
                        if let raw = item.sourceURL, let url = URL(string: raw) {
                            self.sources[item.id] = url
                        }
                        if !self.pendingQueue.contains(item.id) { self.pendingQueue.append(item.id) }
                    default:
                        break
                    }
                }
                self.saveIndex()
                self.pump()
            }
        }
    }

    /// 系统回调里把「后台会话全部事件处理完」的 completionHandler 交过来
    func attachBackgroundCompletion(_ handler: @escaping () -> Void) {
        sessionDelegate.backgroundCompletion = handler
    }

    // MARK: 查询

    var finishedItems: [DownloadItem] { items.filter { $0.state == .finished } }
    var runningItems: [DownloadItem] { items.filter { $0.state == .running } }
    var pausedItems: [DownloadItem] { items.filter { $0.state == .paused } }
    var queuedItems: [DownloadItem] { items.filter { $0.state == .queued } }

    var totalBytes: Int64 { finishedItems.reduce(0) { $0 + $1.bytes } }

    func item(for id: String) -> DownloadItem? { items.first { $0.id == id } }

    func localURL(for id: String) -> URL? {
        guard let item = item(for: id), item.state == .finished, let name = item.fileName else { return nil }
        let url = folder.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func isDownloaded(_ id: String) -> Bool { localURL(for: id) != nil }
    func hasResumeData(_ id: String) -> Bool { readResume(id) != nil }

    func queuePosition(of id: String) -> Int? {
        guard let index = pendingQueue.firstIndex(of: id) else { return nil }
        return index + 1
    }

    // MARK: 入队

    @discardableResult
    func start(_ song: Song, headers: [String: String] = [:]) -> DownloadStartResult {
        // 「仅 Wi-Fi」开着但现在是蜂窝 → 不入队，交给调用方提示
        if PlaybackSettings.shared.blocksDownloadNow { return .needsWiFi }
        if !headers.isEmpty { headersByID[song.id] = headers }
        if let existing = item(for: song.id) {
            switch existing.state {
            case .finished: return .alreadyDownloaded
            case .running:  return .downloading
            case .queued:   return .queued
            case .paused:   return resume(song) ? .resumed : enqueue(song, from: existing.progress)
            case .failed:   break
            }
        }
        if let url = song.audioURL { sources[song.id] = url }
        return enqueue(song, from: item(for: song.id)?.progress ?? 0)
    }

    private func enqueue(_ song: Song, from progress: Double) -> DownloadStartResult {
        if sources[song.id] == nil, let url = song.audioURL { sources[song.id] = url }
        guard sources[song.id] != nil || readResume(song.id) != nil else { return .noSource }

        upsert(DownloadItem(id: song.id,
                            title: song.title,
                            artist: song.artist,
                            fileName: nil,
                            bytes: 0,
                            state: .queued,
                            progress: progress,
                            createdAt: Date().timeIntervalSince1970,
                            sourceURL: song.audioURL?.absoluteString))

        if !pendingQueue.contains(song.id) { pendingQueue.append(song.id) }

        let wasIdle = activeID == nil
        pump()
        saveIndex()
        return wasIdle && activeID == song.id ? .started : .queued
    }

    private func pump() {
        guard activeID == nil else { return }

        while let next = pendingQueue.first {
            pendingQueue.removeFirst()

            guard let item = item(for: next), item.state == .queued else { continue }

            if let data = readResume(next) {
                begin(id: next, url: nil, resumeData: data)
                return
            }
            guard let url = sources[next] else {
                update(next) { $0.state = .failed; $0.failure = "没有可用的下载地址" }
                continue
            }
            begin(id: next, url: url, resumeData: nil)
            return
        }
    }

    private func begin(id: String, url: URL?, resumeData: Data?) {
        activeID = id
        update(id) { $0.state = .running; $0.failure = nil }

        let task: URLSessionDownloadTask
        if let resumeData {
            task = session.downloadTask(withResumeData: resumeData)
        } else if let url {
            let headers = headersByID[id] ?? [:]
            if headers.isEmpty {
                task = session.downloadTask(with: url)
            } else {
                var request = URLRequest(url: url)
                for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
                task = session.downloadTask(with: request)
            }
        } else {
            update(id) { $0.state = .failed; $0.failure = "参数缺失" }
            activeID = nil
            pump()
            return
        }

        task.taskDescription = id
        tasks[id] = task
        task.resume()
        saveIndex()
    }

    // MARK: 代理回调

    private func setProgress(_ value: Double, for id: String) {
        update(id) { item in
            guard item.state == .running else { return }
            item.progress = min(1, max(item.progress, value))
        }
    }

    private func markFinished(id: String, fileName: String, bytes: Int64) {
        update(id) { item in
            item.fileName = fileName
            item.bytes = bytes
            item.state = .finished
            item.progress = 1
            item.failure = nil
        }
        clearResume(id)
        if activeID == id { activeID = nil }
        tasks[id] = nil
        saveIndex()
        _ = enforceByteLimit(Int64(CachePolicy.shared.downloadLimitMB) * 1024 * 1024)
    }

    private func markCompleted(id: String, error: Error?) {
        tasks[id] = nil
        if activeID == id { activeID = nil }

        if let error {
            // 主动取消：状态由 pause()/remove() 负责，这里只收尾
            if (error as NSError).code == NSURLErrorCancelled { return }

            let resume = (error as NSError).userInfo["NSURLSessionDownloadTaskResumeData"] as? Data
            if let resume {
                writeResume(resume, for: id)
                update(id) { $0.state = .paused; $0.failure = nil }
            } else {
                update(id) { item in
                    item.state = .failed
                    item.failure = error.localizedDescription
                }
            }
        }
        // 成功的情况已经在 didFinishDownloadingTo 处理过
        saveIndex()
        pump()
    }

    // MARK: 暂停 / 继续 / 删除

    func pause(_ id: String) {
        if let index = pendingQueue.firstIndex(of: id) {
            pendingQueue.remove(at: index)
            update(id) { $0.state = .paused }
            saveIndex()
            return
        }
        guard let task = tasks[id] else { return }

        task.cancel { [weak self] data in
            Task { @MainActor in
                guard let self else { return }
                self.tasks[id] = nil
                if let data { self.writeResume(data, for: id) }
                self.update(id) { item in
                    item.state = data == nil ? .failed : .paused
                    if data == nil { item.failure = "暂停失败，需要重新下载" }
                }
                if self.activeID == id { self.activeID = nil }
                self.saveIndex()
                self.pump()
            }
        }
    }

    @discardableResult
    func resume(_ song: Song) -> Bool {
        guard readResume(song.id) != nil else { return false }
        if let url = song.audioURL { sources[song.id] = url }

        update(song.id) { item in
            item.state = .queued
            if let raw = song.audioURL?.absoluteString { item.sourceURL = raw }
        }
        if !pendingQueue.contains(song.id) { pendingQueue.append(song.id) }
        pump()
        saveIndex()
        return true
    }

    func remove(_ id: String) {
        tasks[id]?.cancel()
        tasks[id] = nil
        pendingQueue.removeAll { $0 == id }
        if activeID == id { activeID = nil }

        if let item = item(for: id), let name = item.fileName {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        clearResume(id)
        sources[id] = nil
        headersByID[id] = nil
        items.removeAll { $0.id == id }
        saveIndex()
        pump()
    }

    /// 已完成的总字节超过上限，就从最旧的开始删
    @discardableResult
    func enforceByteLimit(_ max: Int64) -> Int64 {
        guard max > 0 else { return 0 }
        var total = finishedItems.reduce(0) { $0 + $1.bytes }
        guard total > max else { return 0 }

        var freed: Int64 = 0
        for item in finishedItems.sorted(by: { $0.createdAt < $1.createdAt }) {
            guard total > max else { break }
            if let name = item.fileName {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
            clearResume(item.id)
            items.removeAll { $0.id == item.id }
            total -= item.bytes
            freed += item.bytes
        }

        if freed > 0 { saveIndex() }
        return freed
    }

    func clearAll() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        pendingQueue.removeAll()
        activeID = nil
        sources.removeAll()
        headersByID.removeAll()

        for item in items {
            if let name = item.fileName {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
            clearResume(item.id)
        }
        items.removeAll()
        saveIndex()
    }

    // MARK: 内部

    private var indexURL: URL { folder.appendingPathComponent("index.json") }

    private func upsert(_ item: DownloadItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            var merged = item
            merged.progress = max(item.progress, items[index].progress)
            items[index] = merged
        } else {
            items.append(item)
        }
    }

    private func update(_ id: String, _ body: (inout DownloadItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        body(&items[index])
    }

    // MARK: 续传数据

    private func resumeURL(_ id: String) -> URL {
        folder.appendingPathComponent("resume/\(id).dat")
    }

    private func readResume(_ id: String) -> Data? {
        try? Data(contentsOf: resumeURL(id))
    }

    private func writeResume(_ data: Data, for id: String) {
        try? data.write(to: resumeURL(id), options: .atomic)
    }

    private func clearResume(_ id: String) {
        try? FileManager.default.removeItem(at: resumeURL(id))
    }

    // MARK: 索引

    /// 全量落盘：排队/进行中也要存，否则冷启动就不知道还有哪些没下完
    private func saveIndex() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }

        items = saved.compactMap { item in
            var restored = item
            switch item.state {
            case .finished:
                guard let name = item.fileName,
                      FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) else { return nil }
            case .running:
                // 上一次进程里没下完：交给 adoptExistingTasks 对账
                restored.state = .queued
            default:
                break
            }
            return restored
        }
    }
}

// MARK: - 格式化

enum ByteFmt {
    static func text(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, bytes))
    }
}
