//
//  VehicleBodyLocatorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-2 定位优先级与请求入参（IOS-APP-DSN-CR-021 §29.5.1 / §29.6）
//  a) configurationCode 路径不带其他维度；b) modelCode + bodyColorOptionCode；c) 不发请求。
//

import XCTest
@testable import iov

final class VehicleBodyLocatorTests: XCTestCase {

    // MARK: - 归一化

    func testWhitespaceIsNormalizedToNil() {
        let locator = VehicleBodyLocator(configurationCode: "  ", modelCode: "  MODEL-1 ", variantCode: "\n")
        XCTAssertNil(locator.configurationCode)
        XCTAssertNil(locator.variantCode)
        XCTAssertEqual(locator.modelCode, "MODEL-1")
    }

    func testOptionCodesDropBlankItemsAndEmptyArrayBecomesNil() {
        XCTAssertEqual(VehicleBodyLocator(optionCodes: [" OC1 ", "", "OC2"]).optionCodes, ["OC1", "OC2"])
        XCTAssertNil(VehicleBodyLocator(optionCodes: []).optionCodes)
        XCTAssertNil(VehicleBodyLocator(optionCodes: ["  "]).optionCodes)
        XCTAssertNil(VehicleBodyLocator(optionCodes: nil).optionCodes)
    }

    // MARK: - 优先级

    func testConfigurationCodeTakesPriorityAndSendsOnlyThatDimension() throws {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1",
                                         modelCode: "MODEL-1",
                                         variantCode: "VAR-1",
                                         optionCodes: ["OC1"],
                                         bodyColorOptionCode: "COLOR-1")
        XCTAssertEqual(locator.priority, .configuration)

        let request = try XCTUnwrap(locator.request)
        XCTAssertEqual(request.configurationCode, "CFG-1")
        XCTAssertNil(request.modelCode)
        XCTAssertNil(request.variantCode)
        XCTAssertNil(request.bodyColorOptionCode)
        XCTAssertNil(request.optionCodes)

        let parameters = request.parameters
        XCTAssertEqual(Set(parameters.keys), ["configurationCode"])
        XCTAssertEqual(parameters["configurationCode"] as? String, "CFG-1")
    }

    func testExplicitPathRequiresModelCodeAndBodyColorCode() throws {
        let locator = VehicleBodyLocator(configurationCode: nil,
                                         modelCode: "MODEL-1",
                                         variantCode: "VAR-1",
                                         optionCodes: ["OC1", "OC2"],
                                         bodyColorOptionCode: "COLOR-1")
        XCTAssertEqual(locator.priority, .explicit)

        let parameters = try XCTUnwrap(locator.request).parameters
        XCTAssertEqual(Set(parameters.keys), ["modelCode", "variantCode", "bodyColorOptionCode", "optionCodes"])
        XCTAssertEqual(parameters["modelCode"] as? String, "MODEL-1")
        XCTAssertEqual(parameters["bodyColorOptionCode"] as? String, "COLOR-1")
        XCTAssertEqual(parameters["variantCode"] as? String, "VAR-1")
        XCTAssertEqual(parameters["optionCodes"] as? [String], ["OC1", "OC2"])
    }

    func testExplicitPathOmitsMissingOptionalDimensions() throws {
        let locator = VehicleBodyLocator(modelCode: "MODEL-1", bodyColorOptionCode: "COLOR-1")
        let parameters = try XCTUnwrap(locator.request).parameters
        XCTAssertEqual(Set(parameters.keys), ["modelCode", "bodyColorOptionCode"])
    }

    func testMissingDimensionsMeanNoRequest() {
        XCTAssertEqual(VehicleBodyLocator().priority, .unavailable)
        XCTAssertFalse(VehicleBodyLocator().isResolvable)
        XCTAssertNil(VehicleBodyLocator().request)

        // 只有 modelCode 或只有颜色都不满足 b 路径
        XCTAssertEqual(VehicleBodyLocator(modelCode: "MODEL-1").priority, .unavailable)
        XCTAssertEqual(VehicleBodyLocator(bodyColorOptionCode: "COLOR-1").priority, .unavailable)
        XCTAssertNil(VehicleBodyLocator(modelCode: "MODEL-1").request)
    }

    // MARK: - 定位签名（去重 / 缓存归属）

    func testSignatureIsStableAndChangesWithDimensions() {
        let base = VehicleBodyLocator(configurationCode: "CFG-1")
        XCTAssertEqual(base.signature, VehicleBodyLocator(configurationCode: "CFG-1").signature)
        XCTAssertNotEqual(base.signature, VehicleBodyLocator(configurationCode: "CFG-2").signature)

        let withOptions = VehicleBodyLocator(modelCode: "M", optionCodes: ["A", "B"], bodyColorOptionCode: "C")
        let reordered = VehicleBodyLocator(modelCode: "M", optionCodes: ["B", "A"], bodyColorOptionCode: "C")
        XCTAssertNotEqual(withOptions.signature, reordered.signature, "optionCodes 顺序不同视为不同定位")
    }

    // MARK: - VSO DTO → 定位

    func testMyVehicleVoMapsFiveLocatorFields() throws {
        let json = """
        {
          "id": "V-1",
          "type": "ORDER",
          "state": 650,
          "configurationCode": "CFG-1",
          "modelCode": "MODEL-1",
          "variantCode": "VAR-1",
          "optionCodes": ["OC1", " "],
          "bodyColorOptionCode": "COLOR-1"
        }
        """
        let vo = try JSONDecoder().decode(MyVehicleVo.self, from: Data(json.utf8))
        let locator = vo.bodyLocator
        XCTAssertEqual(locator.configurationCode, "CFG-1")
        XCTAssertEqual(locator.modelCode, "MODEL-1")
        XCTAssertEqual(locator.variantCode, "VAR-1")
        XCTAssertEqual(locator.optionCodes, ["OC1"])
        XCTAssertEqual(locator.bodyColorOptionCode, "COLOR-1")
        XCTAssertEqual(locator.priority, .configuration)
    }
}
