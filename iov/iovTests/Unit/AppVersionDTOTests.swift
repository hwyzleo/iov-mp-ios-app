//
//  AppVersionDTOTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
@testable import iov

final class AppVersionDTOTests: XCTestCase {

    func testDecodeFullPayloadAndReleaseNotes() throws {
        let data = appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON()))
        let envelope = try TspManager.makeDecoder().decode(TspResponse<AppVersionCheckDTO>.self, from: data)
        let dto = try XCTUnwrap(envelope.data)
        XCTAssertEqual(dto.platform, "IOS")
        XCTAssertEqual(dto.channel, "APP_STORE")
        XCTAssertEqual(dto.currentVersion, "0.0.4")
        XCTAssertTrue(dto.hasUpdate)
        XCTAssertEqual(dto.updateType, "FORCE")
        XCTAssertEqual(dto.policyEnabled, true)
        XCTAssertEqual(dto.checkedAt, "2026-12-30T08:00:00Z")
        XCTAssertEqual(dto.latestVersion?.versionId, "ver-2")
        XCTAssertEqual(dto.latestVersion?.versionName, "1.2.3")
        XCTAssertEqual(dto.latestVersion?.buildNumber, "12")
        XCTAssertEqual(dto.latestVersion?.releaseNotes?["zh-CN"], "修复已知问题，优化体验")
        XCTAssertEqual(dto.latestVersion?.storeUrl, "https://apps.apple.com/app/id1234567890")
        XCTAssertEqual(dto.latestVersion?.publishedAt, "2026-12-29T08:00:00Z")
    }

    func testMissingHasUpdateFailsDecoding() {
        var payload = appVersionCheckJSON()
        payload.removeValue(forKey: "hasUpdate")
        let data = try! JSONSerialization.data(withJSONObject: payload)
        XCTAssertThrowsError(try JSONDecoder().decode(AppVersionCheckDTO.self, from: data))
    }

    func testTolerantBooleanValues() throws {
        for raw in [true, 1, "true", "TRUE", "1"] as [Any] {
            let payload = appVersionCheckJSON(hasUpdate: raw, updateType: "NONE", latestVersion: nil)
            let data = try JSONSerialization.data(withJSONObject: payload)
            let dto = try JSONDecoder().decode(AppVersionCheckDTO.self, from: data)
            XCTAssertTrue(dto.hasUpdate)
        }
        for raw in [false, 0, "false", "FALSE", "0"] as [Any] {
            let payload = appVersionCheckJSON(hasUpdate: raw, updateType: "NONE", latestVersion: nil)
            let data = try JSONSerialization.data(withJSONObject: payload)
            let dto = try JSONDecoder().decode(AppVersionCheckDTO.self, from: data)
            XCTAssertFalse(dto.hasUpdate)
        }
        var payload = appVersionCheckJSON()
        payload["hasUpdate"] = "not-a-bool"
        let data = try! JSONSerialization.data(withJSONObject: payload)
        XCTAssertThrowsError(try JSONDecoder().decode(AppVersionCheckDTO.self, from: data))
    }

    func testUnknownUpdateTypeIsInvalidResponse() throws {
        let payload = appVersionCheckJSON(updateType: "MAYBE", latestVersion: appVersionLatestJSON())
        let data = appVersionResponseData(payload)
        let envelope = try TspManager.makeDecoder().decode(TspResponse<AppVersionCheckDTO>.self, from: data)
        let dto = try XCTUnwrap(envelope.data)
        let result = AppVersionValidator.validate(dto: dto, context: makeAppVersionContext())
        XCTAssertEqual(result.failure, .invalidResponse)
    }

    func testNoUpdateMustHaveNoneUpdateType() throws {
        let ok = try decodeDTO(appVersionCheckJSON(hasUpdate: false, updateType: "NONE", latestVersion: nil, checkedAt: "2026-12-30T08:00:00Z"))
        switch AppVersionValidator.validate(dto: ok, context: makeAppVersionContext()) {
        case let .success(result):
            XCTAssertFalse(result.hasUpdate)
            XCTAssertEqual(result.updateType, .none)
            XCTAssertNil(result.latestVersion)
            XCTAssertEqual(result.checkedAt, TspManager.parseTimestamp(from: "2026-12-30T08:00:00Z"))
        case let .failure(failure):
            XCTFail("NONE 应为合法成功结果：\(failure)")
        }

        let bad = try decodeDTO(appVersionCheckJSON(hasUpdate: false, updateType: "OPTIONAL", latestVersion: appVersionLatestJSON()))
        XCTAssertEqual(AppVersionValidator.validate(dto: bad, context: makeAppVersionContext()).failure, .invalidResponse)
    }

    func testHasUpdateMustBeConsistentWithUpdateTypeAndLatestVersion() throws {
        let mismatch = try decodeDTO(appVersionCheckJSON(hasUpdate: true, updateType: "NONE", latestVersion: appVersionLatestJSON()))
        XCTAssertEqual(AppVersionValidator.validate(dto: mismatch, context: makeAppVersionContext()).failure, .invalidResponse)

        let missingLatest = try decodeDTO(appVersionCheckJSON(hasUpdate: true, updateType: "FORCE", latestVersion: nil))
        XCTAssertEqual(AppVersionValidator.validate(dto: missingLatest, context: makeAppVersionContext()).failure, .invalidResponse)

        let optional = try decodeDTO(appVersionCheckJSON(hasUpdate: true, updateType: "OPTIONAL", latestVersion: appVersionLatestJSON()))
        guard case let .success(result) = AppVersionValidator.validate(dto: optional, context: makeAppVersionContext()) else {
            return XCTFail("合法 OPTIONAL 应成功")
        }
        XCTAssertEqual(result.updateType, .optional)
        XCTAssertEqual(result.latestVersion?.versionName, "1.2.3")
    }

    func testLatestVersionValidationRejectsMissingZhCNStoreUrlAndVersionName() throws {
        let missingVersionName = try decodeDTO(appVersionCheckJSON(latestVersion: appVersionLatestJSON(versionName: nil)))
        XCTAssertEqual(AppVersionValidator.validate(dto: missingVersionName, context: makeAppVersionContext()).failure, .invalidResponse)

        let blankVersionName = try decodeDTO(appVersionCheckJSON(latestVersion: appVersionLatestJSON(versionName: "  ")))
        XCTAssertEqual(AppVersionValidator.validate(dto: blankVersionName, context: makeAppVersionContext()).failure, .invalidResponse)

        let missingZh = try decodeDTO(appVersionCheckJSON(latestVersion: appVersionLatestJSON(releaseNotes: ["en": "notes"])))
        XCTAssertEqual(AppVersionValidator.validate(dto: missingZh, context: makeAppVersionContext()).failure, .invalidResponse)

        let blankZh = try decodeDTO(appVersionCheckJSON(latestVersion: appVersionLatestJSON(releaseNotes: ["zh-CN": "  "])))
        XCTAssertEqual(AppVersionValidator.validate(dto: blankZh, context: makeAppVersionContext()).failure, .invalidResponse)

        for storeUrl in ["http://apps.apple.com/app/id1", "apps.apple.com/app/id1", "", "https://"] {
            let payload = appVersionCheckJSON(latestVersion: appVersionLatestJSON(storeUrl: storeUrl))
            let dto = try decodeDTO(payload)
            XCTAssertEqual(AppVersionValidator.validate(dto: dto, context: makeAppVersionContext()).failure,
                           .invalidResponse,
                           "非法 storeUrl 必须按 invalidResponse 处理: \(storeUrl)")
        }
    }

    func testResponseContextMismatchIsInvalidResponse() throws {
        let payload = appVersionCheckJSON(platform: "ANDROID", latestVersion: appVersionLatestJSON())
        let dto = try decodeDTO(payload)
        XCTAssertEqual(AppVersionValidator.validate(dto: dto, context: makeAppVersionContext()).failure, .invalidResponse)

        let versionMismatch = try decodeDTO(appVersionCheckJSON(currentVersion: "9.9.9", latestVersion: appVersionLatestJSON()))
        XCTAssertEqual(AppVersionValidator.validate(dto: versionMismatch, context: makeAppVersionContext()).failure, .invalidResponse)
    }

    func testVersionFormatAndContextValidation() {
        XCTAssertTrue(AppVersionVersion.isValidThreePartNumeric("0.0.4"))
        XCTAssertTrue(AppVersionVersion.isValidThreePartNumeric("1.2.3"))
        XCTAssertTrue(AppVersionVersion.isValidThreePartNumeric("10.20.30"))
        XCTAssertFalse(AppVersionVersion.isValidThreePartNumeric(""))
        XCTAssertFalse(AppVersionVersion.isValidThreePartNumeric("1.2"))
        XCTAssertFalse(AppVersionVersion.isValidThreePartNumeric("1.2.3.4"))
        XCTAssertFalse(AppVersionVersion.isValidThreePartNumeric("1.2.a"))
        XCTAssertFalse(AppVersionVersion.isValidThreePartNumeric("1..3"))
        XCTAssertTrue(makeAppVersionContext().isValid)
        XCTAssertFalse(makeAppVersionContext(currentVersion: "1.2").isValid)
    }

    private func decodeDTO(_ payload: [String: Any]) throws -> AppVersionCheckDTO {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(AppVersionCheckDTO.self, from: data)
    }
}

private extension Result where Failure == AppVersionFailure {
    var failure: AppVersionFailure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
