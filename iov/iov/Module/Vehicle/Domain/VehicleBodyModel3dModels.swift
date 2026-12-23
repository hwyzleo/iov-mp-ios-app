//
//  VehicleBodyModel3dModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  爱车页 3D 车模 Domain 纯值类型与文件缓存（IOS-APP-DSN-CR-037 §45.4 / §45.5）
//
//  - 可用性：unavailable / available（仅当 resolve 成功且存在可用 usdz）
//  - 下载态：idle / loading / loaded(localURL) / error
//  - 文件缓存键：model3d-{model3dId}-{version}-{sha256}（不含短期 downloadUrl）
//  - 定位优先级完全复用 CR-021 `VehicleBodyLocator`；显式维度按 mobile 3D 契约
//    仅传 modelCode / variantCode? / bodyColorOptionCode?（不传 optionCodes）。
//

import Foundation

// MARK: - 3D 资产与可用性

/// 可用的 USDZ 车模资产（来自 resolve / reissue 响应）
struct BodyModel3dAsset: Equatable {
    var model3dId: String
    var version: Int64
    var sha256: String
    /// 短期下载地址（仅用于当前下载，不写入缓存键）
    var usdzDownloadUrl: String
    var downloadExpiresAt: Date?
    var contentType: String?
    var sizeBytes: Int64?
}

/// 3D 车模可用性（解析失败 / 非 ACTIVE / 仅 glb / usdz 缺失 → unavailable）
enum BodyModel3dAvailability: Equatable {
    case unavailable
    case available(BodyModel3dAsset)

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var asset: BodyModel3dAsset? {
        if case let .available(asset) = self { return asset }
        return nil
    }
}

/// usdz 下载/加载状态
enum BodyModel3dDownloadState: Equatable {
    case idle
    case loading
    case loaded(URL)
    case error
}

// MARK: - URL 与响应映射

enum VehicleBodyModel3dURL {
    /// 仅接受绝对 http/https 且 host 非空；其余一律不可渲染/下载
    static func isValid(_ raw: String?) -> Bool {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return false
        }
        return url.host?.isEmpty == false
    }
}

/// 云端 DTO → Domain 资产（唯一映射入口；任一必需字段缺失/非法均返回 nil → unavailable）
enum BodyModel3dAssetMapper {

    static func asset(from bean: VehicleBodyModel3dBean) -> BodyModel3dAsset? {
        guard let model3dId = VehicleBodyLocator.normalized(bean.model3dId) else { return nil }
        // 仅 ACTIVE 可用（无 ACTIVE / 停用均不展示入口）
        guard let status = bean.status?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              status == "ACTIVE" else {
            return nil
        }
        guard let version = bean.version,
              let usdz = bean.usdz,
              let sha256 = VehicleBodyLocator.normalized(usdz.sha256),
              let downloadUrl = usdz.downloadUrl,
              VehicleBodyModel3dURL.isValid(downloadUrl) else {
            return nil
        }
        return BodyModel3dAsset(model3dId: model3dId,
                                version: version,
                                sha256: sha256,
                                usdzDownloadUrl: downloadUrl,
                                downloadExpiresAt: usdz.downloadExpiresAt,
                                contentType: VehicleBodyLocator.normalized(usdz.contentType),
                                sizeBytes: usdz.sizeBytes)
    }
}

// MARK: - 定位 → 3D 请求入参

extension VehicleBodyLocator {
    /// mobile 3D resolve 请求体（纯函数）：
    /// - configurationCode 非空 → 只传 configurationCode；
    /// - 否则 modelCode + bodyColorOptionCode 都非空 → 传显式维度（variantCode 可选）；
    /// - 都不满足 → nil（不发请求 = 无 3D）。
    var model3dRequest: [String: Any]? {
        switch priority {
        case .configuration:
            guard let configurationCode else { return nil }
            return ["configurationCode": configurationCode]
        case .explicit:
            guard let modelCode, let bodyColorOptionCode else { return nil }
            var body: [String: Any] = ["modelCode": modelCode]
            if let variantCode { body["variantCode"] = variantCode }
            body["bodyColorOptionCode"] = bodyColorOptionCode
            return body
        case .unavailable:
            return nil
        }
    }
}

// MARK: - USDZ 文件缓存

/// 3D usdz 文件缓存（键 model3d-{model3dId}-{version}-{sha256}）
///
/// 目录：`Caches/vehicleModel3d/`（可被系统回收）；键不含 downloadUrl / 查询参数。
final class VehicleBodyModel3dCache {

    static let shared = VehicleBodyModel3dCache()

    private let fileManager: FileManager
    private let directoryURL: URL
    private let ioQueue = DispatchQueue(label: "com.hwyz.iov.vehicle-model3d-cache", qos: .utility)

    init(fileManager: FileManager = .default, directory: URL? = nil) {
        self.fileManager = fileManager
        self.directoryURL = directory ?? Self.defaultDirectory(fileManager: fileManager)
    }

    // MARK: 键与路径

    /// 缓存键（纯函数）：三元组缺失/空白时不可缓存
    static func cacheKey(model3dId: String?, version: Int64?, sha256: String?) -> String? {
        guard let model3dId = VehicleBodyLocator.normalized(model3dId),
              let sha256 = VehicleBodyLocator.normalized(sha256),
              let version else {
            return nil
        }
        return "model3d-\(model3dId)-\(version)-\(sha256)"
    }

    /// 文件名安全化：仅保留字母数字与 `.-_`，其余替换为 `_`
    static func safeFileName(for key: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return key.unicodeScalars.map { allowed.contains($0) ? String($0) : "_" }.joined()
    }

    private static func defaultDirectory(fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("vehicleModel3d", isDirectory: true)
    }

    private func fileURL(forKey key: String) -> URL {
        directoryURL.appendingPathComponent(Self.safeFileName(for: key) + ".usdz")
    }

    // MARK: 读写

    /// 命中返回本地文件 URL；未命中返回 nil（不发起网络）
    func cachedFileURL(forKey key: String) -> URL? {
        let url = fileURL(forKey: key)
        return ioQueue.sync {
            guard fileManager.fileExists(atPath: url.path) else { return nil }
            let attrs = try? fileManager.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            return size > 0 ? url : nil
        }
    }

    /// 原子写入缓存；成功返回本地文件 URL
    func store(data: Data, forKey key: String) -> URL? {
        guard !data.isEmpty else { return nil }
        let url = fileURL(forKey: key)
        return ioQueue.sync {
            ensureDirectory()
            do {
                try data.write(to: url, options: .atomic)
                return url
            } catch {
                return nil
            }
        }
    }

    private func ensureDirectory() {
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try? fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }
    }
}
