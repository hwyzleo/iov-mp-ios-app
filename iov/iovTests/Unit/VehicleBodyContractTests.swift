//
//  VehicleBodyContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-4 契约解码与请求构造（IOS-APP-DSN-CR-021 §29.4 / §29.12）
//  以 MDM 已发布实现（MobileVehicleBodyControllerTest）的响应样例为准：
//  成功码 000000、`package` 键、packageVersion/assetId/sizeBytes/downloadExpiresAt 为 Long、
//  schemaVersion/assetVersion 为 Integer。另断言 VSO `myVehicleVo` 五字段的旧响应兼容性。
//

import XCTest
import Alamofire
@testable import iov

final class VehicleBodyContractTests: XCTestCase {

    private static let resolvePath = "/api/mobile/vehicleBody/v1/resolve"

    // MARK: - 请求构造

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        // 让 URLSession 队列中可能存在的延迟异步请求先落地，避免污染本测试（测试间异步隔离）
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        StubURLProtocol.reset()
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession())
        AppGlobalState.shared.refreshLoginStatus()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse.json(tspEnvelope(code: "000000",
                                                          data: Self.samplePayload()))
        }
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        super.tearDown()
    }

    func testResolveRequestUsesConfigurationCodeOnly() {
        let locator = VehicleBodyLocator(configurationCode: "CFG000001",
                                         modelCode: "MODEL-1",
                                         variantCode: "VARIANT_A",
                                         optionCodes: ["OC1"],
                                         bodyColorOptionCode: "COLOR-1")
        let request = locator.request!
        send(request)

        let recorded = StubURLProtocol.requests.last
        XCTAssertEqual(recorded?.httpMethod, "POST")
        XCTAssertEqual(recorded?.url?.path, Self.resolvePath)

        let body = recorded?.avatarTestJSONBody()
        XCTAssertEqual(Set(body?.keys.map { $0 } ?? []), ["configurationCode"])
        XCTAssertEqual(body?["configurationCode"] as? String, "CFG000001")
    }

    func testResolveRequestUsesExplicitDimensions() {
        let locator = VehicleBodyLocator(modelCode: "MODEL-1",
                                         variantCode: "VARIANT_A",
                                         optionCodes: ["OC_EXT_WHEEL_BLACK"],
                                         bodyColorOptionCode: "COLOR-1")
        send(locator.request!)

        let body = StubURLProtocol.requests.last?.avatarTestJSONBody()
        XCTAssertEqual(Set(body?.keys.map { $0 } ?? []),
                       ["modelCode", "variantCode", "bodyColorOptionCode", "optionCodes"])
        XCTAssertEqual(body?["optionCodes"] as? [String], ["OC_EXT_WHEEL_BLACK"])
    }

    func testTspApiDecodesRealMdmEnvelope() throws {
        var decoded: TspResponse<VehicleBodyResolveResponse>?
        let done = expectation(description: "resolve")
        resolveVehicleBody(VehicleBodyLocator(configurationCode: "CFG000001").request!.parameters) { result in
            if case let .success(response) = result { decoded = response }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)

        let response = try XCTUnwrap(decoded)
        XCTAssertEqual(response.code, "000000")
        XCTAssertTrue(response.isSuccess)

        let data = try XCTUnwrap(response.data)
        let package = try XCTUnwrap(data.packageInfo)
        XCTAssertEqual(package.packageId, "PKG-0001")
        XCTAssertEqual(package.packageVersion, 7)
        XCTAssertEqual(package.sha256, "sha256-package")
        XCTAssertEqual(package.manifestSha256, "sha256-manifest")
        XCTAssertEqual(package.downloadExpiresAt, 1_900_000_000_000)

        let manifest = try XCTUnwrap(data.manifest)
        XCTAssertEqual(manifest.schemaVersion, 2)
        let assets = try XCTUnwrap(manifest.assets)
        XCTAssertEqual(assets.count, 2)
        XCTAssertEqual(assets[0].assetId, 11)
        XCTAssertEqual(assets[0].assetVersion, 3)
        XCTAssertEqual(assets[0].variantCode, "VARIANT_A")
        XCTAssertEqual(assets[0].appliesTo, [])
        XCTAssertEqual(assets[0].sizeBytes, 1024)
    }

    // MARK: - 解码容错

    func testDecodesNumericFieldsSentAsStrings() throws {
        let json = """
        {
          "package": { "packageId": "PKG-1", "packageVersion": "7", "sha256": "sha", "downloadExpiresAt": "1900000000000" },
          "manifest": { "schemaVersion": "2", "assets": [
            { "assetId": "11", "assetVersion": "3", "sizeBytes": "1024", "viewCode": "MAIN", "stateCode": "NORMAL", "assetRole": "FULL_IMAGE", "imageUrl": "https://img.example.com/11.png" }
          ] }
        }
        """
        let decoded = try JSONDecoder().decode(VehicleBodyResolveResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.packageInfo?.packageVersion, 7)
        XCTAssertEqual(decoded.packageInfo?.downloadExpiresAt, 1_900_000_000_000)
        XCTAssertEqual(decoded.manifest?.schemaVersion, 2)
        XCTAssertEqual(decoded.manifest?.assets?.first?.assetId, 11)
        XCTAssertEqual(decoded.manifest?.assets?.first?.sizeBytes, 1024)
    }

    func testMissingAndNullFieldsDecodeToNil() throws {
        let json = """
        { "package": { "packageId": null, "packageVersion": null, "sha256": null },
          "manifest": { "schemaVersion": null, "assets": null } }
        """
        let decoded = try JSONDecoder().decode(VehicleBodyResolveResponse.self, from: Data(json.utf8))
        XCTAssertNil(decoded.packageInfo?.packageId)
        XCTAssertNil(decoded.packageInfo?.packageVersion)
        XCTAssertNil(decoded.packageInfo?.sha256)
        XCTAssertNil(decoded.manifest?.schemaVersion)
        XCTAssertNil(decoded.manifest?.assets)

        let empty = try JSONDecoder().decode(VehicleBodyResolveResponse.self, from: Data("{}".utf8))
        XCTAssertNil(empty.packageInfo)
        XCTAssertNil(empty.manifest)
    }

    func testAssetDecodingDoesNotThrowOnTypeMismatch() throws {
        let json = """
        { "assetId": {}, "viewCode": 1, "imageUrl": [], "appliesTo": "OC1" }
        """
        let asset = try JSONDecoder().decode(VehicleBodyAsset.self, from: Data(json.utf8))
        XCTAssertNil(asset.assetId)
        XCTAssertNil(asset.imageUrl)
        XCTAssertNil(asset.appliesTo)
    }

    func testPackageKeyIsMappedFromJSON() throws {
        let json = #"{"package":{"packageId":"PKG-1"},"manifest":{"assets":[]}}"#
        let decoded = try JSONDecoder().decode(VehicleBodyResolveResponse.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.packageInfo?.packageId, "PKG-1")
        XCTAssertEqual(decoded.manifest?.assets, [])
    }

    // MARK: - VSO myVehicleList 前向/向后兼容

    func testMyVehicleVoDecodesLegacyPayloadWithoutLocatorFields() throws {
        let json = """
        { "id": "V-1", "type": "ORDER", "state": 650, "displayName": "车", "saleModelImages": ["https://img.example.com/m.png"] }
        """
        let vo = try JSONDecoder().decode(MyVehicleVo.self, from: Data(json.utf8))
        XCTAssertNil(vo.configurationCode)
        XCTAssertNil(vo.modelCode)
        XCTAssertNil(vo.variantCode)
        XCTAssertNil(vo.optionCodes)
        XCTAssertNil(vo.bodyColorOptionCode)
        XCTAssertEqual(vo.bodyLocator, .empty, "旧响应不得推断出任何定位维度")
    }

    func testMyVehicleVoNullDoesNotBecomeEmptyString() throws {
        let json = """
        { "id": "V-1", "type": "ORDER", "state": 650,
          "configurationCode": null, "modelCode": null, "variantCode": null,
          "optionCodes": null, "bodyColorOptionCode": null }
        """
        let vo = try JSONDecoder().decode(MyVehicleVo.self, from: Data(json.utf8))
        XCTAssertNil(vo.configurationCode)
        XCTAssertNil(vo.modelCode)
        XCTAssertNil(vo.variantCode)
        XCTAssertNil(vo.optionCodes)
        XCTAssertNil(vo.bodyColorOptionCode)
    }

    // MARK: - 源码级纪律

    func testSourceNeverUsesDownloadUrlOrPackagePathForImage() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("iov")
        let files = ["Module/Vehicle/Page/VehiclePage.swift",
                     "Module/Vehicle/Page/VehicleBindingViews.swift"]
        for file in files {
            let source = try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
            XCTAssertFalse(source.contains("downloadUrl"), "\(file) 不得使用 downloadUrl 渲染图片")
            XCTAssertTrue(source.contains("bodyImageUrl"), "\(file) 必须接入车体图优先逻辑")
        }
    }

    // MARK: - 帮助

    private func send(_ request: VehicleBodyResolveRequest) {
        let done = expectation(description: "post")
        resolveVehicleBody(request.parameters) { _ in done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    /// MDM `MobileVehicleBodyControllerTest#resolveReturnsPackageAndManifest` 的同构样例
    static func samplePayload() -> [String: Any] {
        return [
            "package": [
                "packageId": "PKG-0001",
                "packageVersion": 7,
                "sha256": "sha256-package",
                "manifestSha256": "sha256-manifest",
                "downloadUrl": "https://cos.example.com/pkg.zip",
                "downloadExpiresAt": 1_900_000_000_000
            ],
            "manifest": [
                "schemaVersion": 2,
                "assets": [
                    [
                        "assetId": 11,
                        "assetVersion": 3,
                        "variantCode": "VARIANT_A",
                        "viewCode": "MAIN",
                        "stateCode": "NORMAL",
                        "assetRole": "FULL_IMAGE",
                        "sortOrder": 0,
                        "appliesTo": [],
                        "width": 1080,
                        "height": 1920,
                        "sizeBytes": 1024,
                        "sha256": "sha-file-11",
                        "imageUrl": "https://img.example.com/KEY-11"
                    ],
                    [
                        "assetId": 12,
                        "viewCode": "SIDE",
                        "stateCode": "NORMAL",
                        "assetRole": "FULL_IMAGE",
                        "appliesTo": ["OC_EXT_WHEEL_BLACK"],
                        "imageUrl": "https://img.example.com/KEY-12"
                    ]
                ]
            ]
        ]
    }

    private func resolveVehicleBody(_ parameters: [String: Any],
                                    completion: @escaping (Result<TspResponse<VehicleBodyResolveResponse>, Error>) -> Void) {
        let api = VehicleBodyAPI(client: makeStubbedAPIClient())
        Task { completion(await api.resolveVehicleBody(parameters)) }
    }
}
