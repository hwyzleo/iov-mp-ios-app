//
//  AppVersionServiceTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
import Alamofire
@testable import iov

final class AppVersionServiceTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeService(_ client: APIClientProtocol? = nil) -> RealAppVersionService {
        let api = AppVersionAPI(client: client ?? makeStubbedAPIClient())
        return RealAppVersionService(api: api)
    }

    func testSuccessForceMapsResult() async {
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON())))
        }
        let result = await makeService().check(context: makeAppVersionContext())
        guard case let .success(checkResult) = result else {
            return XCTFail("应成功")
        }
        XCTAssertTrue(checkResult.hasUpdate)
        XCTAssertEqual(checkResult.updateType, .force)
        XCTAssertEqual(checkResult.latestVersion?.versionName, "1.2.3")
        XCTAssertEqual(checkResult.latestVersion?.releaseNotesText, "修复已知问题，优化体验")
        XCTAssertEqual(checkResult.latestVersion?.storeUrl, "https://apps.apple.com/app/id1234567890")
        XCTAssertEqual(checkResult.latestVersion?.publishedAt, TspManager.parseTimestamp(from: "2026-12-29T08:00:00Z"))
        XCTAssertEqual(checkResult.checkedAt, TspManager.parseTimestamp(from: "2026-12-30T08:00:00Z"))
    }

    func testSuccessNoneMapsNoUpdate() async {
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(hasUpdate: false, updateType: "NONE", latestVersion: nil)))
        }
        let result = await makeService().check(context: makeAppVersionContext())
        guard case let .success(checkResult) = result else {
            return XCTFail("应成功")
        }
        XCTAssertFalse(checkResult.hasUpdate)
        XCTAssertEqual(checkResult.updateType, .none)
        XCTAssertNil(checkResult.latestVersion)
    }

    func testInvalidLocalVersionMakesZeroRequests() async {
        StubURLProtocol.handler = { _ in .json(appVersionResponseData(appVersionCheckJSON())) }
        for context in [makeAppVersionContext(currentVersion: "1.2"),
                        makeAppVersionContext(currentVersion: "a.b.c"),
                        makeAppVersionContext(currentVersion: "")] {
            let result = await makeService().check(context: context)
            XCTAssertEqual(result.failure, .invalidLocalVersion)
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testBusinessCodeAndHTTPErrorMapToServiceFailure() async {
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(nil, code: "105031"))
        }
        let biz = await makeService().check(context: makeAppVersionContext())
        XCTAssertEqual(biz.failure, .service(httpStatus: 200, code: "105031"))

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 503, body: appVersionResponseData(nil, code: "105035"))
        }
        let http = await makeService().check(context: makeAppVersionContext())
        XCTAssertEqual(http.failure, .service(httpStatus: 503, code: "105035"))
    }

    func testInvalidResponseForMalformedPayloadAndMissingData() async {
        let malformedPayloads: [[String: Any]] = [
            appVersionCheckJSON(hasUpdate: true, updateType: "FORCE", latestVersion: nil),
            appVersionCheckJSON(hasUpdate: true, updateType: "UNKNOWN", latestVersion: appVersionLatestJSON()),
            appVersionCheckJSON(hasUpdate: true, updateType: "FORCE", latestVersion: appVersionLatestJSON(releaseNotes: ["en": "missing zh"])),
            appVersionCheckJSON(hasUpdate: true, updateType: "FORCE", latestVersion: appVersionLatestJSON(storeUrl: "http://insecure.example.com"))
        ]
        for payload in malformedPayloads {
            StubURLProtocol.reset()
            StubURLProtocol.handler = { _ in .json(appVersionResponseData(payload)) }
            let result = await makeService().check(context: makeAppVersionContext())
            XCTAssertEqual(result.failure, .invalidResponse, "结构/字段异常必须失败而不是无更新")
        }

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(appVersionResponseData(nil)) }
        let missingData = await makeService().check(context: makeAppVersionContext())
        XCTAssertEqual(missingData.failure, .invalidResponse)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(Data("not-json".utf8)) }
        let nonJSON = await makeService().check(context: makeAppVersionContext())
        XCTAssertEqual(nonJSON.failure, .invalidResponse)
    }

    func testNetworkErrorMapsToNetwork() async {
        let client = FailingAppVersionAPIClient(error: URLError(.notConnectedToInternet))
        let result = await makeService(client).check(context: makeAppVersionContext())
        XCTAssertEqual(result.failure, .network)

        let afClient = FailingAppVersionAPIClient(error: AFError.sessionTaskFailed(error: URLError(.timedOut)))
        let afResult = await makeService(afClient).check(context: makeAppVersionContext())
        XCTAssertEqual(afResult.failure, .network)
    }
}

private extension Result where Failure == AppVersionFailure {
    var failure: AppVersionFailure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
