//
//  AppVersionTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import Foundation
import XCTest
import Alamofire
@testable import iov

// MARK: - JSON 夹具

func appVersionLatestJSON(versionId: Any? = "ver-2",
                          versionName: Any? = "1.2.3",
                          buildNumber: Any? = "12",
                          releaseNotes: Any? = ["zh-CN": "修复已知问题，优化体验"],
                          storeUrl: Any? = "https://apps.apple.com/app/id1234567890",
                          publishedAt: Any? = "2026-12-29T08:00:00Z") -> [String: Any] {
    var payload: [String: Any] = [:]
    if let versionId = versionId { payload["versionId"] = versionId }
    if let versionName = versionName { payload["versionName"] = versionName }
    if let buildNumber = buildNumber { payload["buildNumber"] = buildNumber }
    if let releaseNotes = releaseNotes { payload["releaseNotes"] = releaseNotes }
    if let storeUrl = storeUrl { payload["storeUrl"] = storeUrl }
    if let publishedAt = publishedAt { payload["publishedAt"] = publishedAt }
    return payload
}

func appVersionCheckJSON(platform: Any? = "IOS",
                         channel: Any? = "APP_STORE",
                         currentVersion: Any? = "0.0.4",
                         hasUpdate: Any? = true,
                         updateType: Any? = "FORCE",
                         latestVersion: Any? = nil,
                         minSupportedVersion: Any? = nil,
                         policyEnabled: Any? = true,
                         checkedAt: Any? = "2026-12-30T08:00:00Z") -> [String: Any] {
    var payload: [String: Any] = [:]
    if let platform = platform { payload["platform"] = platform }
    if let channel = channel { payload["channel"] = channel }
    if let currentVersion = currentVersion { payload["currentVersion"] = currentVersion }
    if let hasUpdate = hasUpdate { payload["hasUpdate"] = hasUpdate }
    if let updateType = updateType { payload["updateType"] = updateType }
    if let latestVersion = latestVersion { payload["latestVersion"] = latestVersion }
    if let minSupportedVersion = minSupportedVersion { payload["minSupportedVersion"] = minSupportedVersion }
    if let policyEnabled = policyEnabled { payload["policyEnabled"] = policyEnabled }
    if let checkedAt = checkedAt { payload["checkedAt"] = checkedAt }
    return payload
}

func appVersionResponseData(_ payload: [String: Any]? = nil,
                            code: String = "000000") -> Data {
    return tspEnvelope(code: code, data: payload)
}

func makeAppVersionContext(currentVersion: String = "0.0.4",
                           buildNumber: String = "4",
                           platform: String = "IOS",
                           channel: String = "APP_STORE") -> AppVersionContext {
    return AppVersionContext(platform: platform,
                             channel: channel,
                             currentVersion: currentVersion,
                             buildNumber: buildNumber)
}

func makeAppVersionInfo(versionId: String = "ver-2",
                        versionName: String = "1.2.3",
                        storeUrl: String = "https://apps.apple.com/app/id1234567890") -> AppVersionInfo {
    return AppVersionInfo(versionId: versionId,
                          versionName: versionName,
                          buildNumber: "12",
                          releaseNotes: ["zh-CN": "修复已知问题，优化体验"],
                          storeUrl: storeUrl,
                          publishedAt: TspManager.parseTimestamp(from: "2026-12-29T08:00:00Z"))
}

func makeAppVersionForceResult(versionName: String = "1.2.3") -> AppVersionCheckResult {
    return AppVersionCheckResult(hasUpdate: true,
                                 updateType: .force,
                                 latestVersion: makeAppVersionInfo(versionName: versionName),
                                 minSupportedVersion: nil,
                                 policyEnabled: true,
                                 checkedAt: Date())
}

func makeAppVersionOptionalResult(versionName: String = "1.2.3") -> AppVersionCheckResult {
    return AppVersionCheckResult(hasUpdate: true,
                                 updateType: .optional,
                                 latestVersion: makeAppVersionInfo(versionName: versionName),
                                 minSupportedVersion: nil,
                                 policyEnabled: false,
                                 checkedAt: Date())
}

func makeAppVersionNoneResult() -> AppVersionCheckResult {
    return AppVersionCheckResult(hasUpdate: false,
                                 updateType: .none,
                                 latestVersion: nil,
                                 minSupportedVersion: nil,
                                 policyEnabled: false,
                                 checkedAt: Date())
}

func makeIsolatedUserDefaults() -> (UserDefaults, String) {
    let suite = "app-version-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (defaults, suite)
}

// MARK: - 服务替身

final class StubAppVersionService: AppVersionServiceProtocol {
    var results: [Result<AppVersionCheckResult, AppVersionFailure>]
    var onCheck: ((AppVersionContext) async -> Result<AppVersionCheckResult, AppVersionFailure>)?
    private(set) var receivedContexts: [AppVersionContext] = []

    init(results: [Result<AppVersionCheckResult, AppVersionFailure>] = []) {
        self.results = results
    }

    init(result: Result<AppVersionCheckResult, AppVersionFailure>) {
        self.results = [result]
    }

    func check(context: AppVersionContext) async -> Result<AppVersionCheckResult, AppVersionFailure> {
        receivedContexts.append(context)
        if let onCheck = onCheck {
            return await onCheck(context)
        }
        guard !results.isEmpty else {
            return .failure(.invalidResponse)
        }
        return results.removeFirst()
    }
}

final class HoldingAppVersionService: AppVersionServiceProtocol {
    private(set) var callCount = 0
    private var continuation: CheckedContinuation<Result<AppVersionCheckResult, AppVersionFailure>, Never>?

    func check(context: AppVersionContext) async -> Result<AppVersionCheckResult, AppVersionFailure> {
        callCount += 1
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func resume(_ result: Result<AppVersionCheckResult, AppVersionFailure>) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

final class FailingAppVersionAPIClient: APIClientProtocol {
    let error: Error

    init(error: Error) {
        self.error = error
    }

    func request<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<T, Error> {
        .failure(error)
    }

    func sendWithMetadata<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<TspManager.MetadataEnvelope<T>, Error> {
        .failure(error)
    }

    func conditionalGet<T: Decodable>(_ endpoint: APIEndpoint,
                                      ifNoneMatch: String?,
                                      as type: T.Type) async -> Result<TspManager.ConditionalGetOutcome<T>, Error> {
        .failure(error)
    }

    func putBinary(url: String, data: Data, contentType: String) async -> Result<Int, Error> {
        .failure(error)
    }

    func ensureTokenValid() async -> Result<Void, Error> {
        .failure(error)
    }
}
