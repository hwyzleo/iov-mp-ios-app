//
//  AppVersionModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  App 版本管理领域模型：上下文 / 版本号校验 / 响应语义校验 / 缓存策略 / 失败分类
//

import Foundation

enum AppVersionConstants {
    static let platform = "IOS"
    static let channel = "APP_STORE"
    static let policyTTL: TimeInterval = 24 * 60 * 60
}

/// 版本号规则：三段数字（如 0.0.4）
enum AppVersionVersion {
    static func normalized(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              isValidThreePartNumeric(trimmed) else {
            return nil
        }
        return trimmed
    }

    static func isValidThreePartNumeric(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 }
        }
    }
}

/// Store 地址只接受合法 HTTPS
enum AppVersionStoreURL {
    static func validatedHTTPSURL(from raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    static func isValidHTTPS(_ raw: String?) -> Bool {
        validatedHTTPSURL(from: raw) != nil
    }
}

/// 当前运行包上下文：platform / channel 固定，版本号来自 Bundle
struct AppVersionContext: Equatable, Codable {
    let platform: String
    let channel: String
    let currentVersion: String
    let buildNumber: String

    init(platform: String = AppVersionConstants.platform,
         channel: String = AppVersionConstants.channel,
         currentVersion: String,
         buildNumber: String = "") {
        self.platform = platform.trimmingCharacters(in: .whitespacesAndNewlines)
        self.channel = channel.trimmingCharacters(in: .whitespacesAndNewlines)
        self.currentVersion = currentVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        self.buildNumber = buildNumber.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isValid: Bool {
        !platform.isEmpty && !channel.isEmpty && AppVersionVersion.isValidThreePartNumeric(currentVersion)
    }

    /// 当前安装包上下文；版本号缺失或格式非法返回 nil（本地失败、零请求）
    static func current(bundle: Bundle = .main) -> AppVersionContext? {
        guard let version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String,
              AppVersionVersion.isValidThreePartNumeric(version) else {
            return nil
        }
        let build = bundle.infoDictionary?["CFBundleVersion"] as? String ?? ""
        let context = AppVersionContext(platform: AppVersionConstants.platform,
                                        channel: AppVersionConstants.channel,
                                        currentVersion: version,
                                        buildNumber: build)
        return context.isValid ? context : nil
    }
}

enum AppVersionUpdateType: String, Codable, Equatable {
    case none = "NONE"
    case optional = "OPTIONAL"
    case force = "FORCE"

    static func parse(_ raw: String?) -> AppVersionUpdateType? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return AppVersionUpdateType(rawValue: trimmed)
    }
}

/// 领域层最新版本信息（DTO 校验通过后生成）
struct AppVersionInfo: Codable, Equatable {
    let versionId: String
    let versionName: String
    let buildNumber: String?
    let releaseNotes: [String: String]?
    let storeUrl: String
    let publishedAt: Date?

    init(versionId: String,
         versionName: String,
         buildNumber: String? = nil,
         releaseNotes: [String: String]? = nil,
         storeUrl: String,
         publishedAt: Date? = nil) {
        self.versionId = versionId
        self.versionName = versionName
        self.buildNumber = buildNumber
        self.releaseNotes = releaseNotes
        self.storeUrl = storeUrl
        self.publishedAt = publishedAt
    }

    /// 首版展示 zh-CN 更新说明；其余语言仅作容错回退
    var releaseNotesText: String? {
        if let zh = releaseNotes?["zh-CN"]?.trimmingCharacters(in: .whitespacesAndNewlines), !zh.isEmpty {
            return zh
        }
        return releaseNotes?.values.first { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
    }

    var storeURL: URL? {
        AppVersionStoreURL.validatedHTTPSURL(from: storeUrl)
    }
}

struct AppVersionCheckResult: Equatable {
    let hasUpdate: Bool
    let updateType: AppVersionUpdateType
    let latestVersion: AppVersionInfo?
    let minSupportedVersion: String?
    let policyEnabled: Bool
    let checkedAt: Date?

    init(hasUpdate: Bool,
         updateType: AppVersionUpdateType,
         latestVersion: AppVersionInfo? = nil,
         minSupportedVersion: String? = nil,
         policyEnabled: Bool = false,
         checkedAt: Date? = nil) {
        self.hasUpdate = hasUpdate
        self.updateType = updateType
        self.latestVersion = latestVersion
        self.minSupportedVersion = minSupportedVersion
        self.policyEnabled = policyEnabled
        self.checkedAt = checkedAt
    }
}

/// 强制策略缓存模型（仅非敏感版本信息，TTL 24h）
struct ForceUpdatePolicy: Codable, Equatable {
    static let ttl: TimeInterval = AppVersionConstants.policyTTL

    let platform: String
    let channel: String
    let currentVersion: String
    let info: AppVersionInfo
    let fetchedAt: Date
    let expiresAt: Date

    init(platform: String,
         channel: String,
         currentVersion: String,
         info: AppVersionInfo,
         fetchedAt: Date,
         expiresAt: Date) {
        self.platform = platform
        self.channel = channel
        self.currentVersion = currentVersion
        self.info = info
        self.fetchedAt = fetchedAt
        self.expiresAt = expiresAt
    }

    init(context: AppVersionContext, info: AppVersionInfo, fetchedAt: Date) {
        self.init(platform: context.platform,
                  channel: context.channel,
                  currentVersion: context.currentVersion,
                  info: info,
                  fetchedAt: fetchedAt,
                  expiresAt: fetchedAt.addingTimeInterval(ForceUpdatePolicy.ttl))
    }

    /// 适用性：上下文匹配且严格 `now < expiresAt`（恰好 24h 视为过期）
    func isValid(for context: AppVersionContext, now: Date) -> Bool {
        platform == context.platform
            && channel == context.channel
            && currentVersion == context.currentVersion
            && now < expiresAt
    }
}

enum AppVersionFailure: Error, Equatable {
    case invalidLocalVersion
    case network
    case service(httpStatus: Int?, code: String?)
    case invalidResponse
    case storeUnavailable

    var messageKey: String {
        switch self {
        case .invalidLocalVersion:
            return "app_version_check_failed_local_version"
        case .network:
            return "app_version_check_failed_network"
        case .service:
            return "app_version_check_failed_service"
        case .invalidResponse:
            return "app_version_check_failed_invalid"
        case .storeUnavailable:
            return "app_version_store_unavailable"
        }
    }
}

enum AppVersionManualResult: Equatable {
    case upToDate
    case failure(AppVersionFailure)
}

typealias ManualCheckResult = AppVersionManualResult

struct ForceUpdatePresentation: Identifiable, Equatable {
    let policy: ForceUpdatePolicy
    let fromCache: Bool

    init(policy: ForceUpdatePolicy, fromCache: Bool) {
        self.policy = policy
        self.fromCache = fromCache
    }

    var id: String {
        "force-\(policy.info.versionId)-\(policy.info.versionName)-\(policy.expiresAt.timeIntervalSince1970)-\(fromCache)"
    }

    var info: AppVersionInfo { policy.info }
}

struct OptionalUpdatePresentation: Identifiable, Equatable {
    let info: AppVersionInfo

    init(info: AppVersionInfo) {
        self.info = info
    }

    var id: String {
        "optional-\(info.versionId)-\(info.versionName)-\(info.storeUrl)"
    }
}

/// 响应语义校验：服务端权威 + 字段完整性校验，异常一律 invalidResponse（不冒充无更新）
enum AppVersionValidator {

    static func validate(dto: AppVersionCheckDTO,
                         context: AppVersionContext) -> Result<AppVersionCheckResult, AppVersionFailure> {
        guard let responsePlatform = dto.platform?.trimmingCharacters(in: .whitespacesAndNewlines),
              let responseChannel = dto.channel?.trimmingCharacters(in: .whitespacesAndNewlines),
              let responseVersion = dto.currentVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
              !responsePlatform.isEmpty,
              !responseChannel.isEmpty,
              !responseVersion.isEmpty,
              responsePlatform == context.platform,
              responseChannel == context.channel,
              responseVersion == context.currentVersion else {
            return .failure(.invalidResponse)
        }

        guard let updateType = AppVersionUpdateType.parse(dto.updateType) else {
            return .failure(.invalidResponse)
        }

        if !dto.hasUpdate {
            guard updateType == .none else {
                return .failure(.invalidResponse)
            }
            return .success(AppVersionCheckResult(hasUpdate: false,
                                                  updateType: .none,
                                                  latestVersion: nil,
                                                  minSupportedVersion: normalizedOptional(dto.minSupportedVersion),
                                                  policyEnabled: dto.policyEnabled,
                                                  checkedAt: parsedTimestamp(dto.checkedAt)))
        }

        guard updateType == .optional || updateType == .force else {
            return .failure(.invalidResponse)
        }
        guard let latestDTO = dto.latestVersion else {
            return .failure(.invalidResponse)
        }
        guard let info = mapInfo(latestDTO) else {
            return .failure(.invalidResponse)
        }
        return .success(AppVersionCheckResult(hasUpdate: true,
                                              updateType: updateType,
                                              latestVersion: info,
                                              minSupportedVersion: normalizedOptional(dto.minSupportedVersion),
                                              policyEnabled: dto.policyEnabled,
                                              checkedAt: parsedTimestamp(dto.checkedAt)))
    }

    private static func mapInfo(_ dto: AppVersionInfoDTO) -> AppVersionInfo? {
        guard let versionName = dto.versionName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !versionName.isEmpty else {
            return nil
        }
        guard let releaseNotes = dto.releaseNotes,
              let zh = releaseNotes["zh-CN"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !zh.isEmpty else {
            return nil
        }
        guard let storeUrl = dto.storeUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              AppVersionStoreURL.isValidHTTPS(storeUrl) else {
            return nil
        }
        let versionId = dto.versionId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let buildNumber = normalizedOptional(dto.buildNumber)
        let publishedAt = parsedTimestamp(dto.publishedAt)
        return AppVersionInfo(versionId: versionId,
                              versionName: versionName,
                              buildNumber: buildNumber,
                              releaseNotes: releaseNotes,
                              storeUrl: storeUrl,
                              publishedAt: publishedAt)
    }

    private static func normalizedOptional(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func parsedTimestamp(_ raw: String?) -> Date? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return TspManager.parseTimestamp(from: trimmed)
    }
}

/// UI 展示映射与文案 key（不展示原始错误码）
enum AppVersionPresenter {
    static let startupFailureNoticeKey = "app_version_startup_check_failed_notice"

    static func releaseNotes(for info: AppVersionInfo) -> String {
        info.releaseNotesText ?? ""
    }

    static func versionText(_ versionName: String) -> String {
        "v\(versionName)"
    }

    static func formattedVersionText(key: String, versionName: String) -> String {
        String(format: NSLocalizedString(key, comment: ""), versionName)
    }
}
