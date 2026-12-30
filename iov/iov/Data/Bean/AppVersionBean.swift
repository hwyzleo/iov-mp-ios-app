//
//  AppVersionBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  App 版本检查 DTO（MKT-CMS / EDD-SGW 匿名路由）：
//  GET /api/mobile/app/version/v1/check
//

import Foundation

/// 容错布尔解码（true/false、1/0、字符串 true/false 等）
enum AppVersionFieldDecoding {
    static func bool<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Bool? {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int.self, forKey: key) {
            return value != 0
        }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return value != 0
        }
        if let text = try? container.decode(String.self, forKey: key) {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }

    static func string<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let value = try? container.decode(String.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int64.self, forKey: key) {
            return String(value)
        }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return String(value)
        }
        return nil
    }

    static func stringDictionary<K: CodingKey>(_ container: KeyedDecodingContainer<K>,
                                               forKey key: K) -> [String: String]? {
        guard let raw = try? container.decode([String: AppVersionTolerantString].self, forKey: key) else {
            return nil
        }
        var result: [String: String] = [:]
        for (language, wrapped) in raw {
            if let value = wrapped.value {
                result[language] = value
            }
        }
        return result.isEmpty ? nil : result
    }
}

private struct AppVersionTolerantString: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            value = text
        } else if let int = try? container.decode(Int64.self) {
            value = String(int)
        } else if let double = try? container.decode(Double.self), double.isFinite {
            value = String(double)
        } else {
            value = nil
        }
    }
}

/// 最新版本 DTO（所有字段保持可选，语义完整性由 `AppVersionValidator` 统一校验）
struct AppVersionInfoDTO: Codable, Equatable {
    let versionId: String?
    let versionName: String?
    let buildNumber: String?
    let releaseNotes: [String: String]?
    let storeUrl: String?
    let publishedAt: String?

    enum CodingKeys: String, CodingKey {
        case versionId, versionName, buildNumber, releaseNotes, storeUrl, publishedAt
    }

    init(versionId: String? = nil,
         versionName: String? = nil,
         buildNumber: String? = nil,
         releaseNotes: [String: String]? = nil,
         storeUrl: String? = nil,
         publishedAt: String? = nil) {
        self.versionId = versionId
        self.versionName = versionName
        self.buildNumber = buildNumber
        self.releaseNotes = releaseNotes
        self.storeUrl = storeUrl
        self.publishedAt = publishedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        versionId = AppVersionFieldDecoding.string(container, forKey: .versionId)
        versionName = AppVersionFieldDecoding.string(container, forKey: .versionName)
        buildNumber = AppVersionFieldDecoding.string(container, forKey: .buildNumber)
        releaseNotes = AppVersionFieldDecoding.stringDictionary(container, forKey: .releaseNotes)
        storeUrl = AppVersionFieldDecoding.string(container, forKey: .storeUrl)
        publishedAt = AppVersionFieldDecoding.string(container, forKey: .publishedAt)
    }
}

/// 检查响应 data DTO：`hasUpdate` 缺失/非法解码失败（上游按 invalidResponse 处理）
struct AppVersionCheckDTO: Codable, Equatable {
    let platform: String?
    let channel: String?
    let currentVersion: String?
    let hasUpdate: Bool
    let updateType: String?
    let latestVersion: AppVersionInfoDTO?
    let minSupportedVersion: String?
    let policyEnabled: Bool
    let checkedAt: String?

    enum CodingKeys: String, CodingKey {
        case platform, channel, currentVersion, hasUpdate, updateType
        case latestVersion, minSupportedVersion, policyEnabled, checkedAt
    }

    init(platform: String? = nil,
         channel: String? = nil,
         currentVersion: String? = nil,
         hasUpdate: Bool,
         updateType: String? = nil,
         latestVersion: AppVersionInfoDTO? = nil,
         minSupportedVersion: String? = nil,
         policyEnabled: Bool = false,
         checkedAt: String? = nil) {
        self.platform = platform
        self.channel = channel
        self.currentVersion = currentVersion
        self.hasUpdate = hasUpdate
        self.updateType = updateType
        self.latestVersion = latestVersion
        self.minSupportedVersion = minSupportedVersion
        self.policyEnabled = policyEnabled
        self.checkedAt = checkedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        platform = AppVersionFieldDecoding.string(container, forKey: .platform)
        channel = AppVersionFieldDecoding.string(container, forKey: .channel)
        currentVersion = AppVersionFieldDecoding.string(container, forKey: .currentVersion)
        updateType = AppVersionFieldDecoding.string(container, forKey: .updateType)
        minSupportedVersion = AppVersionFieldDecoding.string(container, forKey: .minSupportedVersion)
        checkedAt = AppVersionFieldDecoding.string(container, forKey: .checkedAt)
        policyEnabled = AppVersionFieldDecoding.bool(container, forKey: .policyEnabled) ?? false
        latestVersion = (try? container.decodeIfPresent(AppVersionInfoDTO.self, forKey: .latestVersion)) ?? nil

        // hasUpdate 为权威必需字段：缺失或类型非法即解码失败，不得默认为 false
        guard let parsedHasUpdate = AppVersionFieldDecoding.bool(container, forKey: .hasUpdate) else {
            throw DecodingError.dataCorruptedError(forKey: .hasUpdate,
                                                   in: container,
                                                   debugDescription: "hasUpdate missing or invalid")
        }
        hasUpdate = parsedHasUpdate
    }
}
