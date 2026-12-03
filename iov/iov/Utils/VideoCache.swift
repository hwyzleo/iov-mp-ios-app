//
//  VideoCache.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/4.
//
//  车型视频背景磁盘缓存（修复 BUG：购车页每次切换 Tab 都重新拉流导致卡顿）
//
//  - 以视频 URL 的 SHA256 作文件名落盘到 Caches 目录，命中后播放本地文件，
//    `readyToPlay` 近乎瞬时，不再受网络与 buffer 影响；
//  - 单文件 ≤ 30MB、总量 ≤ 200MB（LRU 按最近使用时间淘汰），超限直接放弃缓存（不落盘）；
//  - 同一 URL 的并发下载合并为一次回调，避免 TabView 预构建导致重复请求；
//  - 允许蜂窝网络下载（预下载）；缓存目录在 Caches 下，可被系统回收，也可由设置页清理；
//  - 统一由 `CacheManager` 统计与清理。
//

import CryptoKit
import Foundation

/// 视频缓存策略（纯值类型，便于单测断言上限与默认值）
struct VideoCacheConfiguration: Equatable {
    /// 单文件上限，超过则不缓存
    var singleFileLimit: Int64
    /// 缓存总量上限，超过按最近使用时间淘汰
    var totalLimit: Int64

    /// 唯一标准配置：单文件 30MB、总量 200MB
    static let standard = VideoCacheConfiguration(singleFileLimit: 30 * 1024 * 1024,
                                                 totalLimit: 200 * 1024 * 1024)
}

/// 视频缓存错误
enum VideoCacheError: Error {
    /// 超出单文件上限
    case oversized
    /// 非 2xx 响应
    case badResponse
    /// 落盘失败
    case storageFailed
}

/// 视频磁盘缓存：URL 级去重下载 + LRU 容量控制
final class VideoCache {

    static let shared = VideoCache()

    let configuration: VideoCacheConfiguration
    private let fileManager: FileManager
    private let directoryURL: URL
    /// 串行 IO 队列，所有缓存状态只在该队列上读写
    private let ioQueue = DispatchQueue(label: "com.hwyz.iov.video-cache", qos: .utility)

    private var inFlightCompletions: [String: [(Result<URL, Error>) -> Void]] = [:]
    private var activeDownloads: [String: VideoCacheDownload] = [:]

    init(configuration: VideoCacheConfiguration = .standard,
         fileManager: FileManager = .default,
         directory: URL? = nil) {
        self.configuration = configuration
        self.fileManager = fileManager
        self.directoryURL = directory ?? Self.defaultDirectory(fileManager: fileManager)
    }

    // MARK: - 路径

    private static func defaultDirectory(fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("MarketingVideos", isDirectory: true)
    }

    /// 远程地址对应的本地缓存文件路径（纯计算，不判断是否存在）
    func fileURL(for remoteURL: URL) -> URL {
        let digest = SHA256.hash(data: Data(remoteURL.absoluteString.utf8))
        let key = digest.map { String(format: "%02x", $0) }.joined()
        return directoryURL.appendingPathComponent(key + "." + Self.fileExtension(for: remoteURL))
    }

    /// 仅保留常见视频容器扩展名，其余统一按 mp4 存放
    private static func fileExtension(for remoteURL: URL) -> String {
        let allowed: Set<String> = ["mp4", "mov", "m4v"]
        let ext = remoteURL.pathExtension.lowercased()
        return allowed.contains(ext) ? ext : "mp4"
    }

    // MARK: - 查询

    /// 命中缓存返回本地文件地址，未命中返回 nil（可在任意线程调用）
    func cachedFileURL(for remoteURL: URL) -> URL? {
        let candidate = fileURL(for: remoteURL)
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        // 异步刷新访问时间，作为 LRU 淘汰依据，避免阻塞调用方（通常为主线程）
        ioQueue.async { [weak self] in
            self?.touch(candidate)
        }
        return candidate
    }

    // MARK: - 下载

    /// 下载并缓存；命中缓存时直接回调成功。回调在主线程。
    func download(_ remoteURL: URL, completion: @escaping (Result<URL, Error>) -> Void) {
        ioQueue.async { [weak self] in
            guard let self else { return }
            if let cached = self.cachedFileURLOnIOQueue(remoteURL) {
                self.deliver(.success(cached), to: [completion])
                return
            }
            let key = self.fileURL(for: remoteURL).lastPathComponent
            if self.inFlightCompletions[key] != nil {
                // 同一 URL 已在下载，合并回调
                self.inFlightCompletions[key]?.append(completion)
                return
            }
            self.inFlightCompletions[key] = [completion]
            self.startDownload(remoteURL, key: key)
        }
    }

    private func startDownload(_ remoteURL: URL, key: String) {
        let download = VideoCacheDownload(remoteURL: remoteURL,
                                          limit: configuration.singleFileLimit) { [weak self] result in
            guard let self else { return }
            self.ioQueue.async {
                self.activeDownloads[key] = nil
                let completions = self.inFlightCompletions.removeValue(forKey: key) ?? []
                switch result {
                case let .success(temporaryURL):
                    do {
                        let finalURL = try self.store(temporaryURL: temporaryURL, for: remoteURL)
                        self.trimToLimit(keeping: finalURL)
                        self.deliver(.success(finalURL), to: completions)
                    } catch {
                        self.deliver(.failure(error), to: completions)
                    }
                case let .failure(error):
                    self.deliver(.failure(error), to: completions)
                }
            }
        }
        activeDownloads[key] = download
        download.resume()
    }

    private func cachedFileURLOnIOQueue(_ remoteURL: URL) -> URL? {
        let candidate = fileURL(for: remoteURL)
        guard fileManager.fileExists(atPath: candidate.path) else { return nil }
        touch(candidate)
        return candidate
    }

    private func deliver(_ result: Result<URL, Error>, to completions: [(Result<URL, Error>) -> Void]) {
        guard !completions.isEmpty else { return }
        DispatchQueue.main.async {
            completions.forEach { $0(result) }
        }
    }

    // MARK: - 落盘与容量控制

    @discardableResult
    private func store(temporaryURL: URL, for remoteURL: URL) throws -> URL {
        do {
            try ensureDirectory()
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw VideoCacheError.storageFailed
        }
        let destination = fileURL(for: remoteURL)
        if fileManager.fileExists(atPath: destination.path) {
            try? fileManager.removeItem(at: destination)
        }
        do {
            try fileManager.moveItem(at: temporaryURL, to: destination)
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw VideoCacheError.storageFailed
        }
        touch(destination)
        return destination
    }

    private func ensureDirectory() throws {
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return
        }
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func touch(_ url: URL) {
        try? fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    /// 超出总量上限时按最近使用时间淘汰（`keeping` 为刚写入的文件，不淘汰）
    func trimToLimit(keeping keepURL: URL? = nil) {
        guard let files = try? fileManager.contentsOfDirectory(at: directoryURL,
                                                               includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                                                               options: [.skipsHiddenFiles]) else {
            return
        }
        var entries: [(url: URL, accessedAt: Date, size: Int64)] = files.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]) else {
                return nil
            }
            return (url, values.contentModificationDate ?? .distantPast, Int64(values.fileSize ?? 0))
        }
        var total = entries.reduce(Int64(0)) { $0 + $1.size }
        guard total > configuration.totalLimit else { return }
        entries.sort { $0.accessedAt < $1.accessedAt }
        for entry in entries where total > configuration.totalLimit {
            if let keepURL, entry.url == keepURL { continue }
            if (try? fileManager.removeItem(at: entry.url)) != nil {
                total -= entry.size
            }
        }
    }

    // MARK: - 统计与清理

    /// 当前缓存占用（字节）；回调在主线程
    func totalSize(completion: @escaping (UInt) -> Void) {
        ioQueue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async { completion(0) }
                return
            }
            let size = self.currentTotalSize()
            DispatchQueue.main.async {
                completion(UInt(max(0, size)))
            }
        }
    }

    private func currentTotalSize() -> Int64 {
        guard let files = try? fileManager.contentsOfDirectory(at: directoryURL,
                                                               includingPropertiesForKeys: [.fileSizeKey],
                                                               options: [.skipsHiddenFiles]) else {
            return 0
        }
        return files.reduce(Int64(0)) { partial, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return partial + Int64(size)
        }
    }

    /// 清空视频缓存；回调在主线程
    func clear(completion: (() -> Void)? = nil) {
        ioQueue.async { [weak self] in
            guard let self else { return }
            if let files = try? self.fileManager.contentsOfDirectory(at: self.directoryURL,
                                                                     includingPropertiesForKeys: nil,
                                                                     options: [.skipsHiddenFiles]) {
                files.forEach { _ = try? self.fileManager.removeItem(at: $0) }
            }
            DispatchQueue.main.async {
                completion?()
            }
        }
    }
}

// MARK: - 单文件下载（带体积上限保护）

private final class VideoCacheDownload: NSObject, URLSessionDownloadDelegate {

    private let remoteURL: URL
    private let limit: Int64
    private let completion: (Result<URL, Error>) -> Void

    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var temporaryURL: URL?
    private var didFinish = false

    init(remoteURL: URL, limit: Int64, completion: @escaping (Result<URL, Error>) -> Void) {
        self.remoteURL = remoteURL
        self.limit = limit
        self.completion = completion
        super.init()
    }

    func resume() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        // 允许蜂窝网络预下载（需求确认项）
        configuration.allowsCellularAccess = true
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 30
        let task = session.downloadTask(with: request)
        self.task = task
        task.resume()
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit {
            // 超限直接中断，避免大文件占满缓存与流量
            downloadTask.cancel()
            finish(.failure(VideoCacheError.oversized))
        }
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let http = downloadTask.response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            finish(.failure(VideoCacheError.badResponse))
            return
        }
        if http.expectedContentLength > 0, http.expectedContentLength > limit {
            finish(.failure(VideoCacheError.oversized))
            return
        }
        // location 在方法返回后即失效，必须先拷到自己的临时文件
        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent("VideoCache-" + UUID().uuidString + ".mp4")
        do {
            try FileManager.default.copyItem(at: location, to: target)
        } catch {
            finish(.failure(VideoCacheError.storageFailed))
            return
        }
        temporaryURL = target
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        suspendSession()
        if error != nil {
            finish(.failure(error ?? VideoCacheError.badResponse))
            return
        }
        guard let temporaryURL else {
            finish(.failure(VideoCacheError.badResponse))
            return
        }
        self.temporaryURL = nil
        finish(.success(temporaryURL))
    }

    private func suspendSession() {
        session?.finishTasksAndInvalidate()
        session = nil
    }

    private func finish(_ result: Result<URL, Error>) {
        guard !didFinish else { return }
        didFinish = true
        if case .failure = result, let temporaryURL {
            try? FileManager.default.removeItem(at: temporaryURL)
            self.temporaryURL = nil
        }
        completion(result)
    }
}
