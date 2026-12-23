//
//  VehicleBodyBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  MDM 移动端车体图渲染清单响应（MDM-DSN-CR-044 §2.1 / IOS-APP-DSN-CR-021 §29.4）
//
//  契约纪律：
//  - 全部字段可选：服务端可空、字段演进不破坏解码，**不用非可选 + 默认值伪造数据**；
//  - 数值字段按 MDM 实际类型建模（packageVersion / assetId / sizeBytes / downloadExpiresAt 为 Long，
//    schemaVersion / assetVersion 为 Integer），并容忍字符串形态作为契约漂移缓冲；
//  - `package` 是 Swift 关键字：属性名 `packageInfo`，`CodingKeys` 映射 JSON 键 "package"；
//  - 只建模渲染所需字段，不建模包内路径、sourceObjectKey 等内部字段。
//

import Foundation

// MARK: - 数值/字符串双形态解码（契约实际下发数字）

enum VehicleBodyDecoding {

    /// 数字优先、字符串兜底；缺失 / null / 非法值统一返回 nil
    static func int64<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> Int64? {
        if let value = try? container.decodeIfPresent(Int64.self, forKey: key) {
            return value
        }
        if let value = try? container.decodeIfPresent(Double.self, forKey: key), value.isFinite {
            return Int64(value)
        }
        if let value = try? container.decodeIfPresent(String.self, forKey: key) {
            return Int64(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    /// Int 由 Int64 收敛（越界返回 nil，不截断）
    static func int<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> Int? {
        guard let value = int64(container, key), let exact = Int(exactly: value) else { return nil }
        return exact
    }

    /// 字符串优先、数字兜底（保持原值，不做业务归一）
    static func string<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> String? {
        if let value = try? container.decodeIfPresent(String.self, forKey: key) {
            return value
        }
        if let value = int64(container, key) {
            return String(value)
        }
        return nil
    }

    /// 时间字段容错：ISO-8601 / 数字 epoch（毫秒或秒）/ 数字字符串；解析失败返回 nil
    static func date<K: CodingKey>(_ container: KeyedDecodingContainer<K>, _ key: K) -> Date? {
        if let text = try? container.decodeIfPresent(String.self, forKey: key) {
            return TspManager.parseTimestamp(from: text)
        }
        if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
            return TspManager.date(fromEpochNumber: value)
        }
        return nil
    }
}

// MARK: - 响应模型

/// `POST /api/mobile/vehicleBody/v1/resolve` 的 data
struct VehicleBodyResolveResponse: Codable, Equatable {
    /// JSON 键为 `package`（Swift 关键字）
    var packageInfo: VehicleBodyPackageInfo?
    var manifest: VehicleBodyManifest?

    enum CodingKeys: String, CodingKey {
        case packageInfo = "package"
        case manifest
    }

    init(packageInfo: VehicleBodyPackageInfo? = nil, manifest: VehicleBodyManifest? = nil) {
        self.packageInfo = packageInfo
        self.manifest = manifest
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        packageInfo = try? container.decode(VehicleBodyPackageInfo.self, forKey: .packageInfo)
        manifest = try? container.decode(VehicleBodyManifest.self, forKey: .manifest)
    }
}

/// 资源包信息（缓存键来源：packageId + packageVersion + sha256）
struct VehicleBodyPackageInfo: Codable, Equatable {
    var packageId: String?
    /// MDM 实际下发 Long
    var packageVersion: Int64?
    /// 整包 SHA-256
    var sha256: String?
    /// manifest.json SHA-256（本期不参与缓存键，仅保留事实）
    var manifestSha256: String?
    /// 整包下载地址（本期不使用；不下载整包）
    var downloadUrl: String?
    /// epoch 毫秒
    var downloadExpiresAt: Int64?

    enum CodingKeys: String, CodingKey {
        case packageId, packageVersion, sha256, manifestSha256, downloadUrl, downloadExpiresAt
    }

    init(packageId: String? = nil,
         packageVersion: Int64? = nil,
         sha256: String? = nil,
         manifestSha256: String? = nil,
         downloadUrl: String? = nil,
         downloadExpiresAt: Int64? = nil) {
        self.packageId = packageId
        self.packageVersion = packageVersion
        self.sha256 = sha256
        self.manifestSha256 = manifestSha256
        self.downloadUrl = downloadUrl
        self.downloadExpiresAt = downloadExpiresAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        packageId = VehicleBodyDecoding.string(container, .packageId)
        packageVersion = VehicleBodyDecoding.int64(container, .packageVersion)
        sha256 = VehicleBodyDecoding.string(container, .sha256)
        manifestSha256 = VehicleBodyDecoding.string(container, .manifestSha256)
        downloadUrl = VehicleBodyDecoding.string(container, .downloadUrl)
        downloadExpiresAt = VehicleBodyDecoding.int64(container, .downloadExpiresAt)
    }
}

/// 渲染清单
struct VehicleBodyManifest: Codable, Equatable {
    /// MDM 实际下发 Integer
    var schemaVersion: Int?
    var assets: [VehicleBodyAsset]?

    enum CodingKeys: String, CodingKey {
        case schemaVersion, assets
    }

    init(schemaVersion: Int? = nil, assets: [VehicleBodyAsset]? = nil) {
        self.schemaVersion = schemaVersion
        self.assets = assets
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = VehicleBodyDecoding.int(container, .schemaVersion)
        assets = try? container.decode([VehicleBodyAsset].self, forKey: .assets)
    }
}

/// 逐图渲染项
struct VehicleBodyAsset: Codable, Equatable {
    /// MDM 实际下发 Long
    var assetId: Int64?
    /// MDM 实际下发 Integer
    var assetVersion: Int?
    var variantCode: String?
    var viewCode: String?
    var stateCode: String?
    /// FULL_IMAGE / OVERLAY
    var assetRole: String?
    var sortOrder: Int?
    var appliesTo: [String]?
    var width: Int?
    var height: Int?
    /// MDM 实际下发 Long
    var sizeBytes: Int64?
    var sha256: String?
    /// 逐图访问地址（公有读）
    var imageUrl: String?

    enum CodingKeys: String, CodingKey {
        case assetId, assetVersion, variantCode, viewCode, stateCode, assetRole
        case sortOrder, appliesTo, width, height, sizeBytes, sha256, imageUrl
    }

    init(assetId: Int64? = nil,
         assetVersion: Int? = nil,
         variantCode: String? = nil,
         viewCode: String? = nil,
         stateCode: String? = nil,
         assetRole: String? = nil,
         sortOrder: Int? = nil,
         appliesTo: [String]? = nil,
         width: Int? = nil,
         height: Int? = nil,
         sizeBytes: Int64? = nil,
         sha256: String? = nil,
         imageUrl: String? = nil) {
        self.assetId = assetId
        self.assetVersion = assetVersion
        self.variantCode = variantCode
        self.viewCode = viewCode
        self.stateCode = stateCode
        self.assetRole = assetRole
        self.sortOrder = sortOrder
        self.appliesTo = appliesTo
        self.width = width
        self.height = height
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.imageUrl = imageUrl
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        assetId = VehicleBodyDecoding.int64(container, .assetId)
        assetVersion = VehicleBodyDecoding.int(container, .assetVersion)
        variantCode = VehicleBodyDecoding.string(container, .variantCode)
        viewCode = VehicleBodyDecoding.string(container, .viewCode)
        stateCode = VehicleBodyDecoding.string(container, .stateCode)
        assetRole = VehicleBodyDecoding.string(container, .assetRole)
        sortOrder = VehicleBodyDecoding.int(container, .sortOrder)
        appliesTo = try? container.decode([String].self, forKey: .appliesTo)
        width = VehicleBodyDecoding.int(container, .width)
        height = VehicleBodyDecoding.int(container, .height)
        sizeBytes = VehicleBodyDecoding.int64(container, .sizeBytes)
        sha256 = VehicleBodyDecoding.string(container, .sha256)
        imageUrl = VehicleBodyDecoding.string(container, .imageUrl)
    }
}

// MARK: - 3D 车模（IOS-APP-DSN-CR-037 / MDM-DSN-CR-045 手机端只读契约）

/// 3D 文件描述（GLB / USDZ 共用；downloadUrl 为短期凭证，不落缓存键）
struct VehicleBodyModel3dFileView: Codable, Equatable {
    var contentType: String?
    var sizeBytes: Int64?
    var sha256: String?
    var downloadUrl: String?
    var downloadExpiresAt: Date?

    enum CodingKeys: String, CodingKey {
        case contentType, sizeBytes, sha256, downloadUrl, downloadExpiresAt
    }

    init(contentType: String? = nil,
         sizeBytes: Int64? = nil,
         sha256: String? = nil,
         downloadUrl: String? = nil,
         downloadExpiresAt: Date? = nil) {
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.downloadUrl = downloadUrl
        self.downloadExpiresAt = downloadExpiresAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        contentType = VehicleBodyDecoding.string(container, .contentType)
        sizeBytes = VehicleBodyDecoding.int64(container, .sizeBytes)
        sha256 = VehicleBodyDecoding.string(container, .sha256)
        downloadUrl = VehicleBodyDecoding.string(container, .downloadUrl)
        downloadExpiresAt = VehicleBodyDecoding.date(container, .downloadExpiresAt)
    }
}

/// `POST /api/mobile/vehicleBody/v1/models3d/resolve` 与 `GET .../models3d/{id}` 的 data
/// 数值与字符串双形态容错；`glb` 必填、`usdz` 可选（iOS 只消费 usdz）；可选字段缺失不抛错。
struct VehicleBodyModel3dBean: Codable, Equatable {
    var model3dId: String?
    var modelCode: String?
    var variantCode: String?
    var bodyColorOptionCode: String?
    var status: String?
    var version: Int64?
    var updatedAt: Date?
    var glb: VehicleBodyModel3dFileView?
    var usdz: VehicleBodyModel3dFileView?

    enum CodingKeys: String, CodingKey {
        case model3dId, modelCode, variantCode, bodyColorOptionCode, status, version, updatedAt, glb, usdz
    }

    init(model3dId: String? = nil,
         modelCode: String? = nil,
         variantCode: String? = nil,
         bodyColorOptionCode: String? = nil,
         status: String? = nil,
         version: Int64? = nil,
         updatedAt: Date? = nil,
         glb: VehicleBodyModel3dFileView? = nil,
         usdz: VehicleBodyModel3dFileView? = nil) {
        self.model3dId = model3dId
        self.modelCode = modelCode
        self.variantCode = variantCode
        self.bodyColorOptionCode = bodyColorOptionCode
        self.status = status
        self.version = version
        self.updatedAt = updatedAt
        self.glb = glb
        self.usdz = usdz
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        model3dId = VehicleBodyDecoding.string(container, .model3dId)
        modelCode = VehicleBodyDecoding.string(container, .modelCode)
        variantCode = VehicleBodyDecoding.string(container, .variantCode)
        bodyColorOptionCode = VehicleBodyDecoding.string(container, .bodyColorOptionCode)
        status = VehicleBodyDecoding.string(container, .status)
        version = VehicleBodyDecoding.int64(container, .version)
        updatedAt = VehicleBodyDecoding.date(container, .updatedAt)
        glb = try? container.decodeIfPresent(VehicleBodyModel3dFileView.self, forKey: .glb)
        usdz = try? container.decodeIfPresent(VehicleBodyModel3dFileView.self, forKey: .usdz)
    }
}

