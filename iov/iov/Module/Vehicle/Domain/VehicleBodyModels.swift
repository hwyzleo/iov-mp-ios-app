//
//  VehicleBodyModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  车体图（MDM 静态，一期）Domain 纯值类型（IOS-APP-DSN-CR-021 §29.5）
//
//  - `VehicleBodyLocator`：定位维度归一（空白串 → nil、空数组 → nil），
//    派生「定位优先级 / 请求入参 / 稳定签名」，不依赖网络与存储；
//  - `BodyImageState` / `BodyImageResult`：状态机与 Service 回调语义；
//  - `VehicleBodyImageURL`：图片地址合法性（http/https + 非空 host），非法一律不渲染；
//  - `VehicleBodyPreservation`：列表刷新时「最近一次可用车体图」的保留策略（纯函数）。
//

import Foundation

// MARK: - 定位维度

/// 车体图定位维度（VSO `myVehicleList` / `VehiclePo` 归一化得到）
///
/// 定位优先级（§29.6）：
/// a) `configurationCode` 非空 → 只带该维度，不附带其他维度；
/// b) 否则 `modelCode` ∧ `bodyColorOptionCode` 都非空 → 显式维度（可带 variantCode / optionCodes）；
/// c) 都不满足 → 不发请求。
struct VehicleBodyLocator: Equatable {
    var configurationCode: String?
    var modelCode: String?
    var variantCode: String?
    var optionCodes: [String]?
    var bodyColorOptionCode: String?

    /// 无任何定位维度
    static let empty = VehicleBodyLocator()

    init(configurationCode: String? = nil,
         modelCode: String? = nil,
         variantCode: String? = nil,
         optionCodes: [String]? = nil,
         bodyColorOptionCode: String? = nil) {
        self.configurationCode = Self.normalized(configurationCode)
        self.modelCode = Self.normalized(modelCode)
        self.variantCode = Self.normalized(variantCode)
        self.optionCodes = Self.normalized(optionCodes)
        self.bodyColorOptionCode = Self.normalized(bodyColorOptionCode)
    }

    /// 空白串归一为 nil（不产生 `""`）
    static func normalized(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// 逐项归一：去空白、丢空项；空数组归一为 nil（不伪造空数组）
    static func normalized(_ values: [String]?) -> [String]? {
        guard let values else { return nil }
        let cleaned = values
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return cleaned.isEmpty ? nil : cleaned
    }

    var priority: VehicleBodyResolvePriority {
        if configurationCode != nil { return .configuration }
        if modelCode != nil, bodyColorOptionCode != nil { return .explicit }
        return .unavailable
    }

    /// 是否可以发起解析请求（c 路径不发请求）
    var isResolvable: Bool { priority != .unavailable }

    /// 请求入参（纯函数，可单测）；不可定位时为 nil
    var request: VehicleBodyResolveRequest? {
        switch priority {
        case .configuration:
            return VehicleBodyResolveRequest(configurationCode: configurationCode)
        case .explicit:
            return VehicleBodyResolveRequest(modelCode: modelCode,
                                             variantCode: variantCode,
                                             bodyColorOptionCode: bodyColorOptionCode,
                                             optionCodes: optionCodes)
        case .unavailable:
            return nil
        }
    }

    /// 定位签名的稳定表示：同一签名 = 同一请求维度（用于去重与缓存索引归属）
    var signature: String {
        let options = optionCodes.map { "o:" + $0.joined(separator: ",") } ?? "o:-"
        return [
            configurationCode ?? "-",
            modelCode ?? "-",
            variantCode ?? "-",
            options,
            bodyColorOptionCode ?? "-"
        ].joined(separator: "|")
    }
}

/// 定位优先级（a / b / c）
enum VehicleBodyResolvePriority: Equatable {
    /// a) 按 configurationCode
    case configuration
    /// b) 按 modelCode + bodyColorOptionCode（+ 可选 variantCode / optionCodes）
    case explicit
    /// c) 定位不足，不发请求
    case unavailable
}

/// 解析请求（只包含当前路径允许的维度）
struct VehicleBodyResolveRequest: Equatable {
    var configurationCode: String?
    var modelCode: String?
    var variantCode: String?
    var bodyColorOptionCode: String?
    var optionCodes: [String]?

    init(configurationCode: String? = nil,
         modelCode: String? = nil,
         variantCode: String? = nil,
         bodyColorOptionCode: String? = nil,
         optionCodes: [String]? = nil) {
        self.configurationCode = configurationCode
        self.modelCode = modelCode
        self.variantCode = variantCode
        self.bodyColorOptionCode = bodyColorOptionCode
        self.optionCodes = optionCodes
    }

    /// 发送给 `VehicleBodyAPI.resolveVehicleBody` 的字典（nil 维度不出现）
    var parameters: [String: Any] {
        var body: [String: Any] = [:]
        if let configurationCode { body["configurationCode"] = configurationCode }
        if let modelCode { body["modelCode"] = modelCode }
        if let variantCode { body["variantCode"] = variantCode }
        if let bodyColorOptionCode { body["bodyColorOptionCode"] = bodyColorOptionCode }
        if let optionCodes { body["optionCodes"] = optionCodes }
        return body
    }
}

// MARK: - 状态与结果

/// 车体图状态（§29.9 状态机）
enum BodyImageState: String, Equatable {
    /// 未开始
    case idle
    /// 解析中（不渲染骨架屏）
    case loading
    /// 已取得可选图片地址
    case loaded
    /// 无可用车体图（回退营销图；历史可用图按保留策略处理）
    case fallback
}

/// Service 回调结果（任何失败均为 `.fallback`，绝不抛错）
enum BodyImageResult: Equatable {
    case loaded(String)
    case fallback

    var imageUrl: String? {
        if case let .loaded(url) = self { return url }
        return nil
    }
}

// MARK: - 图片地址合法性

enum VehicleBodyImageURL {
    /// 仅接受绝对 http/https 且 host 非空；其余（空串、相对路径、包内路径、非法 URL）一律不可渲染
    static func isValid(_ raw: String?) -> Bool {
        guard let value = VehicleBodyLocator.normalized(raw),
              let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return false
        }
        return url.host?.isEmpty == false
    }
}

// MARK: - 列表刷新时的保留策略

/// 「最近一次可用车体图」保留策略（§29.8）
///
/// 列表刷新会清空并重建 `VehiclePo`，若直接把车体图丢掉，每次刷新都会闪回营销图。
/// 规则：定位维度未变化且历史地址合法 → 保留；定位变化 → 清空（旧图属于旧配置，不得冒充）。
enum VehicleBodyPreservation {

    struct Previous: Equatable {
        var locator: VehicleBodyLocator
        var bodyImageUrl: String?
    }

    static func bodyImageUrl(previous: Previous?, newLocator: VehicleBodyLocator) -> String? {
        guard let previous, previous.locator == newLocator else { return nil }
        guard let url = previous.bodyImageUrl, VehicleBodyImageURL.isValid(url) else { return nil }
        return url
    }
}

// MARK: - 云端 DTO → 定位维度

extension MyVehicleVo {
    /// VSO `myVehicleList` 的五维定位字段（均可空，缺失不推断）
    var bodyLocator: VehicleBodyLocator {
        VehicleBodyLocator(configurationCode: configurationCode,
                           modelCode: modelCode,
                           variantCode: variantCode,
                           optionCodes: optionCodes,
                           bodyColorOptionCode: bodyColorOptionCode)
    }
}
