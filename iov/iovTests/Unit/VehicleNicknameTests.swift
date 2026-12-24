//
//  VehicleNicknameTests.swift
//  iovTests
//
//  Created by hwyz_leo on 2026/12/24.
//

import XCTest
@testable import iov

/// 车辆昵称（IOV-TSP-DSN-CR-028）：策略、DTO、契约、服务、Store 与界面接入。
final class VehicleNicknameTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private let vin = "LSVAA123456789012"

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 昵称规范化策略

    func testPolicyNormalizesTrimmedNicknameAndClearsEmpty() {
        XCTAssertEqual(try VehicleNicknamePolicy.normalize(nil).get(), nil)
        XCTAssertEqual(try VehicleNicknamePolicy.normalize("").get(), nil)
        XCTAssertEqual(try VehicleNicknamePolicy.normalize("   ").get(), nil)
        XCTAssertEqual(try VehicleNicknamePolicy.normalize("  小白  ").get(), "小白")
    }

    func testPolicyAcceptsTwentyCodePointsIncludingEmoji() throws {
        let twenty = "😀一二三四五六七八九十一二三四五六七八九"
        XCTAssertEqual(twenty.unicodeScalars.count, 20)
        XCTAssertEqual(try VehicleNicknamePolicy.normalize(twenty).get(), twenty)
    }

    func testPolicyRejectsTooLongAndControlCharacters() {
        let tooLong = "一二三四五六七八九十一二三四五六七八九十一"
        XCTAssertEqual(try? VehicleNicknamePolicy.normalize(tooLong).get(), nil)
        XCTAssertThrowsError(try VehicleNicknamePolicy.normalize(tooLong).get()) { error in
            XCTAssertEqual(error as? VehicleNicknamePolicy.ValidationError, .tooLong)
        }
        for invalid in ["小\n白", "小\t白", "a\u{0000}b"] {
            XCTAssertThrowsError(try VehicleNicknamePolicy.normalize(invalid).get()) { error in
                XCTAssertEqual(error as? VehicleNicknamePolicy.ValidationError, .invalidCharacter)
            }
        }
    }

    // MARK: - DTO 解码

    func testDTOsDecodeNicknameFieldAndTreatMissingAsNil() throws {
        let decoder = JSONDecoder()
        let relation = try decoder.decode(UserVehicleRelationResult.self, from: Data("""
        {"status":"BOUND","vin":"\(vin)","relationId":"REL-1","role":"PRIMARY_USER","vehicleNickname":"小白"}
        """.utf8))
        XCTAssertEqual(relation.vehicleNickname, "小白")

        let missing = try decoder.decode(UserVehicleRelationResult.self, from: Data("""
        {"status":"NOT_BOUND","vin":"\(vin)"}
        """.utf8))
        XCTAssertNil(missing.vehicleNickname)

        let item = try decoder.decode(VehicleBindingItemResult.self, from: Data("""
        {"vin":"\(vin)","relationId":"REL-1","role":"PRIMARY_USER","boundAt":"2026-11-21T10:00:00Z","vehicleNickname":"小白"}
        """.utf8))
        XCTAssertEqual(item.vin, vin)
        XCTAssertEqual(item.vehicleNickname, "小白")
        XCTAssertNotNil(item.boundAt)

        let noNickname = try decoder.decode(VehicleBindingItemResult.self, from: Data("""
        {"vin":"\(vin)","vehicleNickname":null}
        """.utf8))
        XCTAssertNil(noNickname.vehicleNickname)

        let result = try decoder.decode(VehicleNicknameResult.self, from: Data("""
        {"vin":"\(vin)","vehicleNickname":null}
        """.utf8))
        XCTAssertEqual(result.vin, vin)
        XCTAssertNil(result.vehicleNickname)
    }

    // MARK: - 接口契约（请求形态）

    func testQueryVehicleBindingsRequestAndDecode() {
        StubURLProtocol.handler = { _ in
            .json(Self.envelope(data: [
                ["vin": self.vin, "relationId": "REL-1", "role": "PRIMARY_USER",
                 "boundAt": "2026-11-21T10:00:00Z", "vehicleNickname": "小白"],
                ["vin": "LSVAA1234567890AC", "relationId": "REL-2", "role": "PRIMARY_USER",
                 "vehicleNickname": NSNull()]
            ]))
        }
        let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
        let expectation = expectation(description: "bindings")
        var received: Result<[VehicleBindingItemResult], VehicleBindingFailure>?
        service.queryVehicleBindings { result in
            received = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)

        let request = StubURLProtocol.requests.last { $0.url?.path == "/api/mobile/activation/v1/bindings" }
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/activation/v1/bindings")
        guard case let .success(items)? = received else {
            return XCTFail("expect success, got \(String(describing: received))")
        }
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].vehicleNickname, "小白")
        XCTAssertNil(items[1].vehicleNickname)
    }

    func testUpdateVehicleNicknameRequestAndClear() {
        StubURLProtocol.handler = { _ in
            .json(Self.envelope(data: ["vin": self.vin, "vehicleNickname": "小白"]))
        }
        let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
        let expectation = expectation(description: "update")
        var received: Result<VehicleNicknameResult, VehicleBindingFailure>?
        service.updateVehicleNickname(vin: " " + vin.lowercased() + " ", nickname: "  小白  ") { result in
            received = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)

        let request = StubURLProtocol.requests.last { $0.url?.path == "/api/mobile/activation/v1/binding/nickname" }
        XCTAssertEqual(request?.httpMethod, "PUT")
        XCTAssertEqual(request?.url?.path, "/api/mobile/activation/v1/binding/nickname")
        let body = request?.avatarTestJSONBody()
        XCTAssertEqual(body?["vin"] as? String, vin)
        XCTAssertEqual(body?["vehicleNickname"] as? String, "小白")
        guard case let .success(result)? = received else {
            return XCTFail("expect success")
        }
        XCTAssertEqual(result.vin, vin)
        XCTAssertEqual(result.vehicleNickname, "小白")
    }

    func testUpdateVehicleNicknameClearSendsEmptyString() {
        StubURLProtocol.handler = { _ in
            .json(Self.envelope(data: ["vin": self.vin, "vehicleNickname": NSNull()]))
        }
        let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
        let expectation = expectation(description: "clear")
        service.updateVehicleNickname(vin: vin, nickname: "") { _ in expectation.fulfill() }
        wait(for: [expectation], timeout: 5)

        let body = StubURLProtocol.requests.last { $0.url?.path == "/api/mobile/activation/v1/binding/nickname" }?.avatarTestJSONBody()
        XCTAssertEqual(body?["vin"] as? String, vin)
        XCTAssertEqual(body?["vehicleNickname"] as? String, "")
    }

    func testUpdateVehicleNicknameLocalValidationPreventsRequest() {
        let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
        let cases: [(String, String?)] = [
            ("LSVIA123", "小白"),
            (vin, "一二三四五六七八九十一二三四五六七八九十一"),
            (vin, "小\n白")
        ]
        for (invalidVin, nickname) in cases {
            let expectation = expectation(description: "invalid")
            var failure: VehicleBindingFailure?
            service.updateVehicleNickname(vin: invalidVin, nickname: nickname) { result in
                if case let .failure(error) = result { failure = error }
                expectation.fulfill()
            }
            wait(for: [expectation], timeout: 2)
            XCTAssertEqual(failure, .invalidRequest)
        }
        XCTAssertTrue(StubURLProtocol.requests
            .filter { $0.url?.path == "/api/mobile/activation/v1/binding/nickname" }
            .isEmpty, "本地校验失败必须零请求")
    }

    func testUpdateVehicleNicknameMaps401122ToNicknameForbidden() {
        StubURLProtocol.handler = { _ in
            .json(Self.envelope(code: "401122", data: nil))
        }
        let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
        let expectation = expectation(description: "forbidden")
        var failure: VehicleBindingFailure?
        service.updateVehicleNickname(vin: vin, nickname: "小白") { result in
            if case let .failure(error) = result { failure = error }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)
        XCTAssertEqual(failure, .vehicleNicknameForbidden)
        XCTAssertEqual(failure?.localizationKey, "vehicle_binding_error_nickname_forbidden")
    }

    func testUpdateVehicleNicknameMaps401108And401112() {
        let codes = ["401108": VehicleBindingFailure.dependencyUnavailable,
                     "401112": VehicleBindingFailure.invalidRequest]
        for (code, expected) in codes {
            StubURLProtocol.reset()
            StubURLProtocol.handler = { _ in .json(Self.envelope(code: code, data: nil)) }
            let service = RealVehicleBindingService(api: makeStubbedDependencies().vehicleBindingAPI)
            let expectation = expectation(description: code)
            var failure: VehicleBindingFailure?
            service.updateVehicleNickname(vin: vin, nickname: "小白") { result in
                if case let .failure(error) = result { failure = error }
                expectation.fulfill()
            }
            wait(for: [expectation], timeout: 5)
            XCTAssertEqual(failure, expected)
        }
    }

    // MARK: - Store

    func testStoreRefreshMapsNicknamesByNormalizedVinAndIgnoresMissing() {
        let service = FakeNicknameBindingService()
        service.bindingsResult = .success([
            VehicleBindingItemResult(vin: " " + vin.lowercased() + " ", relationId: "R1",
                                     role: "PRIMARY_USER", boundAt: nil, vehicleNickname: " 小白 "),
            VehicleBindingItemResult(vin: "LSVAA1234567890AC", relationId: "R2",
                                     role: "PRIMARY_USER", boundAt: nil, vehicleNickname: "   ")
        ])
        let store = VehicleNicknameStore(service: service)
        store.refresh()

        XCTAssertEqual(service.queryBindingsCallCount, 1)
        XCTAssertEqual(store.nickname(for: vin.lowercased()), "小白")
        XCTAssertNil(store.nickname(for: "LSVAA1234567890AC"))
        XCTAssertNil(store.nickname(for: nil))
    }

    func testStoreRefreshFailureKeepsExistingNicknames() {
        let service = FakeNicknameBindingService()
        service.bindingsResult = .success([
            VehicleBindingItemResult(vin: vin, vehicleNickname: "小白")
        ])
        let store = VehicleNicknameStore(service: service)
        store.refresh()
        XCTAssertEqual(store.nickname(for: vin), "小白")

        service.bindingsResult = .failure(.network)
        store.refresh()
        XCTAssertEqual(store.nickname(for: vin), "小白", "刷新失败不得误清已有昵称")
    }

    func testStoreApplyUpdatesAndClearsAndInvalidatesInFlightRefresh() {
        let service = FakeNicknameBindingService()
        service.holdBindings = true
        let store = VehicleNicknameStore(service: service)
        store.refresh()
        guard let pending = service.pendingBindingsCompletion else {
            return XCTFail("refresh 应发起请求")
        }

        store.apply(vin: vin, nickname: "新昵称")
        XCTAssertEqual(store.nickname(for: vin), "新昵称")

        // 旧刷新迟到响应不得覆盖本地已保存结果
        pending(.success([VehicleBindingItemResult(vin: vin, vehicleNickname: "旧昵称")]))
        XCTAssertEqual(store.nickname(for: vin), "新昵称")

        store.apply(vin: vin, nickname: "")
        XCTAssertNil(store.nickname(for: vin))

        store.apply(vin: vin, nickname: "小白")
        store.clear()
        XCTAssertNil(store.nickname(for: vin))
    }

    func testStoreRefreshDedupesConcurrentRequests() {
        let service = FakeNicknameBindingService()
        service.holdBindings = true
        let store = VehicleNicknameStore(service: service)
        store.refresh()
        store.refresh()
        XCTAssertEqual(service.queryBindingsCallCount, 1)
        service.pendingBindingsCompletion?(.success([]))
    }

    // MARK: - 界面接入

    func testTopBarUsesNicknameThenVinFallback() throws {
        let po = VehiclePo()
        po.id = "V-1"
        po.type = .ACTIVATED
        po.displayName = "寒川03"
        po.vin = "  lsvaa123456789012  "

        let withNickname = VehicleSwitcherItem.make(vehicle: po, nickname: " 小白 ")
        XCTAssertEqual(withNickname.primaryTitle, "小白")
        XCTAssertEqual(withNickname.vin, vin)
        XCTAssertEqual(withNickname.modelName, "寒川03")

        let noNickname = VehicleSwitcherItem.make(vehicle: po, nickname: nil)
        XCTAssertEqual(noNickname.primaryTitle, vin, "昵称未设置时显示车架号")
        XCTAssertNil(noNickname.nickname)

        let blankNickname = VehicleSwitcherItem.make(vehicle: po, nickname: "   ")
        XCTAssertEqual(blankNickname.primaryTitle, vin)

        let missingVin = VehiclePo()
        missingVin.id = "V-2"
        missingVin.displayName = "寒川03"
        missingVin.vin = ""
        let unnamed = VehicleSwitcherItem.make(vehicle: missingVin, nickname: nil)
        XCTAssertNil(unnamed.primaryTitle)
    }

    func testTopBarObservesNicknameStoreAndRefreshes() throws {
        let source = try source("iov/Module/Vehicle/Page/VehiclePage_TopBar.swift")
        XCTAssertTrue(source.contains("VehicleNicknameStore.shared"))
        XCTAssertTrue(source.contains("nicknameStore.nickname(for:"))
        XCTAssertTrue(source.contains("primaryTitle"))
        XCTAssertTrue(source.contains("nicknameStore.refresh()"))
        XCTAssertTrue(source.contains("VehicleSwitcherItem.make(vehicle:"))
        XCTAssertFalse(source.contains("maskedVin"))
        XCTAssertFalse(source.contains("\"开源汽车\""))
    }

    func testSettingPageAllowsEditingNicknameAndLocalizes() throws {
        let source = try source("iov/Module/Vehicle/Page/VehicleSettingPage.swift")
        XCTAssertTrue(source.contains("L10n.vehicle_setting_nickname"))
        XCTAssertTrue(source.contains("VehicleNicknameEditPage"))
        XCTAssertTrue(source.contains("updateVehicleNickname(vin:"))
        XCTAssertTrue(source.contains("VehicleNicknamePolicy.normalize("))
        XCTAssertTrue(source.contains("VehicleNicknameStore.shared"))
        XCTAssertTrue(source.contains("nicknameStore.refresh()"))
        XCTAssertTrue(source.contains("VehicleNicknameStore.shared") &&
                      source.contains("nicknameStore.apply(vin:"))
    }

    func testNicknameLocalizationKeysExistInBothLanguages() throws {
        let zh = try localizationKeys("zh-Hans.lproj/Localizable.strings")
        let en = try localizationKeys("en.lproj/Localizable.strings")
        let required = [
            "vehicle_setting_nickname",
            "vehicle_setting_nickname_not_set",
            "vehicle_setting_nickname_placeholder",
            "vehicle_setting_nickname_hint",
            "vehicle_setting_nickname_save",
            "vehicle_nickname_error_too_long",
            "vehicle_nickname_error_invalid_char",
            "vehicle_nickname_error_vin",
            "vehicle_binding_error_nickname_forbidden"
        ]
        for key in required {
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh-Hans 缺失或为空: \(key)")
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺失或为空: \(key)")
        }
        XCTAssertEqual(Set(zh.keys), Set(en.keys), "中英 key 集合必须一致")
    }

    // MARK: - Helpers

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.projectRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func localizationKeys(_ relativePath: String) throws -> [String: String] {
        let content = try String(contentsOf: Self.projectRoot.appendingPathComponent(relativePath), encoding: .utf8)
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            var value = String(parts[3])
            if value.hasSuffix(";") { value.removeLast() }
            if value.hasSuffix("\"") { value.removeLast() }
            result[String(parts[1])] = value
        }
        return result
    }

    private static func envelope(code: String = "000000", data: Any?) -> Data {
        var payload: [String: Any] = ["code": code, "message": code == "000000" ? "ok" : "error",
                                     "ts": 1_700_000_000_000]
        if let data { payload["data"] = data }
        return try! JSONSerialization.data(withJSONObject: payload)
    }
}

// MARK: - Fake service

private final class FakeNicknameBindingService: VehicleBindingServiceProtocol {

    var bindingsResult: Result<[VehicleBindingItemResult], VehicleBindingFailure> = .success([])
    var holdBindings = false
    private(set) var queryBindingsCallCount = 0
    private(set) var pendingBindingsCompletion: ((Result<[VehicleBindingItemResult], VehicleBindingFailure>) -> Void)?

    func queryRelationship(context: VehiclePageContext, completion: @escaping (VehicleRelationshipState) -> Void) {
        completion(.unknown(.capabilityUnavailable))
    }

    func scanActivationSession(qrToken: String,
                               completion: @escaping (Result<ActivationScanResult, VehicleBindingFailure>) -> Void) {
        completion(.failure(.unknown))
    }

    func cancelActivationSession(sessionId: String,
                                 completion: @escaping (Result<Void, VehicleBindingFailure>) -> Void) {
        completion(.failure(.unknown))
    }

    func confirmVehicleBinding(sessionId: String, idempotencyKey: String,
                               completion: @escaping (Result<ActivationConfirmResult, VehicleBindingFailure>) -> Void) {
        completion(.failure(.unknown))
    }

    func queryBindingOperation(operationId: String,
                               completion: @escaping (Result<ActivationOperationResult, VehicleBindingFailure>) -> Void) {
        completion(.failure(.unknown))
    }

    func queryVehicleBindings(completion: @escaping (Result<[VehicleBindingItemResult], VehicleBindingFailure>) -> Void) {
        queryBindingsCallCount += 1
        if holdBindings {
            pendingBindingsCompletion = completion
        } else {
            completion(bindingsResult)
        }
    }

    func updateVehicleNickname(vin: String, nickname: String?,
                               completion: @escaping (Result<VehicleNicknameResult, VehicleBindingFailure>) -> Void) {
        completion(.failure(.unknown))
    }
}
