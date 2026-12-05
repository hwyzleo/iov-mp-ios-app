//
//  VehicleBodyCache.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  车体图渲染清单磁盘缓存（IOS-APP-DSN-CR-021 §29.5.3）
//
//  - 目录：Caches/vehicleBody/（与 VideoCache 同级，可被系统回收，纳入 CacheManager 统计与清理）；
//  - 清单缓存键：vehicleBody-{packageId}-{packageVersion}-{sha256}（文件名安全处理后拼接），内容为响应 JSON；
//    键不含任何 URL 或临时参数；三元组任一不同即失效；
//  - 车辆索引：vehicleBodyIndex.json，记录「车辆 id → {缓存键, 定位签名}」；
//    冷启动命中索引可先出图（决策 1B：命中先出图，仍会后台请求刷新）；
//  - 只缓存清单 JSON，不下载/缓存 PNG（图片交给 Kingfisher）；不写 Realm。
//

import Foundation

/// 车辆索引条目：缓存键 + 该键对应的定位签名（定位变化即不命中）
struct VehicleBodyCacheEntry: Codable, Equatable {
    var key: String
    var locatorSignature: String
}

/// 缓存命中结果
struct VehicleBodyCacheHit {
    var key: String
    var response: VehicleBodyResolveResponse
}

final class VehicleBodyCache {

    static let shared = VehicleBodyCache()

    private let fileManager: FileManager
    private let directoryURL: URL
    /// 串行 IO 队列，所有缓存状态只在该队列读写
    private let ioQueue = DispatchQueue(label: "com.hwyz.iov.vehicle-body-cache", qos: .utility)

    private static let indexFileName = "vehicleBodyIndex.json"

    init(fileManager: FileManager = .default, directory: URL? = nil) {
        self.fileManager = fileManager
        self.directoryURL = directory ?? Self.defaultDirectory(fileManager: fileManager)
    }

    // MARK: - 键与路径

    /// 清单缓存键（纯函数）：三元组缺失时不可缓存
    static func cacheKey(packageId: String?, packageVersion: Int64?, sha256: String?) -> String? {
        guard let packageId = VehicleBodyLocator.normalized(packageId),
              let sha256 = VehicleBodyLocator.normalized(sha256),
              let packageVersion else {
            return nil
        }
        return "vehicleBody-\(packageId)-\(packageVersion)-\(sha256)"
    }

    /// 文件名安全化：仅保留字母数字与 `.-_`，其余替换为 `_`
    static func safeFileName(for key: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return key.unicodeScalars.map { allowed.contains($0) ? String($0) : "_" }.joined()
    }

    private static func defaultDirectory(fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("vehicleBody", isDirectory: true)
    }

    private func fileURL(forKey key: String) -> URL {
        directoryURL.appendingPathComponent(Self.safeFileName(for: key) + ".json")
    }

    private var indexURL: URL {
        directoryURL.appendingPathComponent(Self.indexFileName)
    }

    // MARK: - 读取

    /// 按「车辆 id + 定位签名」读取缓存清单并选图；命中回调 imageUrl，未命中回调 nil。回调在主线程。
    func cachedBodyImage(for vehicleId: String,
                         locator: VehicleBodyLocator,
                         completion: @escaping (String?) -> Void) {
        guard let vehicleId = VehicleBodyLocator.normalized(vehicleId) else {
            deliverImage(nil, completion)
            return
        }
        ioQueue.async { [weak self] in
            guard let self else { return }
            guard let entry = self.readIndex()[vehicleId],
                  entry.locatorSignature == locator.signature,
                  let response = self.readResponse(forKey: entry.key) else {
                self.deliverImage(nil, completion)
                return
            }
            let url = VehicleBodyRenderSelector.select(from: response.manifest?.assets ?? [],
                                                       variantCode: locator.variantCode)?.imageUrl
            self.deliverImage(VehicleBodyImageURL.isValid(url) ? url : nil, completion)
        }
    }

    /// 缓存命中且可解析时返回完整响应（测试与诊断用）
    func cachedResponse(for vehicleId: String,
                        locator: VehicleBodyLocator,
                        completion: @escaping (VehicleBodyCacheHit?) -> Void) {
        guard let vehicleId = VehicleBodyLocator.normalized(vehicleId) else {
            deliver(nil, completion)
            return
        }
        ioQueue.async { [weak self] in
            guard let self else { return }
            guard let entry = self.readIndex()[vehicleId],
                  entry.locatorSignature == locator.signature,
                  let response = self.readResponse(forKey: entry.key) else {
                self.deliver(nil, completion)
                return
            }
            self.deliver(VehicleBodyCacheHit(key: entry.key, response: response), completion)
        }
    }

    // MARK: - 写入

    /// 同步读取车辆索引（仅缓存在内存前的小文件；供 Service 判定「服务端是否换包」）
    func currentEntry(for vehicleId: String) -> VehicleBodyCacheEntry? {
        guard let vehicleId = VehicleBodyLocator.normalized(vehicleId) else { return nil }
        return ioQueue.sync { readIndex()[vehicleId] }
    }

    /// 写入清单与车辆索引；无有效缓存键（包信息不全）时不缓存，仅回调完成。回调在主线程。
    func store(response: VehicleBodyResolveResponse,
               vehicleId: String?,
               locator: VehicleBodyLocator,
               completion: (() -> Void)? = nil) {
        guard let package = response.packageInfo,
              let key = Self.cacheKey(packageId: package.packageId,
                                      packageVersion: package.packageVersion,
                                      sha256: package.sha256),
              let data = try? JSONEncoder().encode(response) else {
            deliverCompleted(completion)
            return
        }
        let normalizedVehicleId = VehicleBodyLocator.normalized(vehicleId)
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.ensureDirectory()
            try? data.write(to: self.fileURL(forKey: key), options: .atomic)
            if let normalizedVehicleId {
                var index = self.readIndex()
                index[normalizedVehicleId] = VehicleBodyCacheEntry(key: key,
                                                                  locatorSignature: locator.signature)
                self.writeIndex(index)
            }
            self.deliverCompleted(completion)
        }
    }

    // MARK: - 统计与清理

    /// 当前缓存占用（字节，含索引）；回调在主线程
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

    /// 清空车体图清单缓存；回调在主线程
    func clear(completion: (() -> Void)? = nil) {
        ioQueue.async { [weak self] in
            guard let self else { return }
            if let files = try? self.fileManager.contentsOfDirectory(at: self.directoryURL,
                                                                     includingPropertiesForKeys: nil,
                                                                     options: [.skipsHiddenFiles]) {
                files.forEach { _ = try? self.fileManager.removeItem(at: $0) }
            }
            self.deliverCompleted(completion)
        }
    }

    // MARK: - IO 私有实现（仅在 ioQueue 上调用）

    private func ensureDirectory() {
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: directoryURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return
        }
        try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func readIndex() -> [String: VehicleBodyCacheEntry] {
        guard let data = try? Data(contentsOf: indexURL),
              let index = try? JSONDecoder().decode([String: VehicleBodyCacheEntry].self, from: data) else {
            return [:]
        }
        return index
    }

    private func writeIndex(_ index: [String: VehicleBodyCacheEntry]) {
        guard let data = try? JSONEncoder().encode(index) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func readResponse(forKey key: String) -> VehicleBodyResolveResponse? {
        guard let data = try? Data(contentsOf: fileURL(forKey: key)) else { return nil }
        return try? JSONDecoder().decode(VehicleBodyResolveResponse.self, from: data)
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

    // MARK: - 回调派发（主线程）

    private func deliverImage(_ url: String?, _ completion: @escaping (String?) -> Void) {
        DispatchQueue.main.async { completion(url) }
    }

    private func deliver<T>(_ value: T, _ completion: @escaping (T) -> Void) {
        DispatchQueue.main.async { completion(value) }
    }

    private func deliverCompleted(_ completion: (() -> Void)?) {
        guard let completion else { return }
        DispatchQueue.main.async { completion() }
    }
}
