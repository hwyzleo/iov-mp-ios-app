//
//  VehicleBodyRenderSelectorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-1 选图规则（IOS-APP-DSN-CR-021 §29.5.2 / §29.12）
//  纯逻辑：variantCode 精确优先 > 通用 > assetId 数值升序兜底；三个受控码与图片地址过滤。
//

import XCTest
@testable import iov

final class VehicleBodyRenderSelectorTests: XCTestCase {

    private func asset(id: Int64?,
                       variant: String? = nil,
                       view: String? = "MAIN",
                       state: String? = "NORMAL",
                       role: String? = "FULL_IMAGE",
                       imageUrl: String? = "https://img.example.com/a.png") -> VehicleBodyAsset {
        return VehicleBodyAsset(assetId: id,
                                variantCode: variant,
                                viewCode: view,
                                stateCode: state,
                                assetRole: role,
                                imageUrl: imageUrl)
    }

    // MARK: - 优先级

    func testExactVariantWinsOverGenericEvenWithLargerAssetId() {
        let generic = asset(id: 1, variant: nil, imageUrl: "https://img.example.com/generic.png")
        let exact = asset(id: 99, variant: "VARIANT_A", imageUrl: "https://img.example.com/exact.png")

        let picked = VehicleBodyRenderSelector.select(from: [generic, exact], variantCode: "VARIANT_A")

        XCTAssertEqual(picked?.assetId, 99)
        XCTAssertEqual(picked?.imageUrl, "https://img.example.com/exact.png")
    }

    func testGenericIsUsedWhenNoExactMatch() {
        let generic = asset(id: 5, variant: nil, imageUrl: "https://img.example.com/generic.png")

        let picked = VehicleBodyRenderSelector.select(from: [generic], variantCode: "VARIANT_A")

        XCTAssertEqual(picked?.assetId, 5)
    }

    func testOwnVariantNilSkipsExactStepAndUsesGeneric() {
        let variantAsset = asset(id: 1, variant: "VARIANT_A")
        let generic = asset(id: 2, variant: nil, imageUrl: "https://img.example.com/generic.png")

        let picked = VehicleBodyRenderSelector.select(from: [variantAsset, generic], variantCode: nil)

        XCTAssertEqual(picked?.assetId, 2, "本车 variantCode 为 nil 时必须跳过精确匹配，优先通用资产")
    }

    func testFallsBackToAssetIdAscendingWhenNeitherExactNorGeneric() {
        let a = asset(id: 9, variant: "VARIANT_A", imageUrl: "https://img.example.com/9.png")
        let b = asset(id: 10, variant: "VARIANT_B", imageUrl: "https://img.example.com/10.png")

        let picked = VehicleBodyRenderSelector.select(from: [b, a], variantCode: "VARIANT_C")

        XCTAssertEqual(picked?.assetId, 9, "确定性兜底按 assetId 数值升序")
    }

    func testMultipleCandidatesSortByNumericAssetIdNotLexicographic() {
        let nine = asset(id: 9, variant: nil, imageUrl: "https://img.example.com/9.png")
        let ten = asset(id: 10, variant: nil, imageUrl: "https://img.example.com/10.png")

        let picked = VehicleBodyRenderSelector.select(from: [ten, nine], variantCode: nil)

        XCTAssertEqual(picked?.assetId, 9, "字符串排序会让 \"10\" < \"9\"，必须按数值")
    }

    func testAssetWithoutAssetIdSortsLast() {
        let missing = asset(id: nil, variant: nil, imageUrl: "https://img.example.com/none.png")
        let identified = asset(id: 3, variant: nil, imageUrl: "https://img.example.com/3.png")

        let picked = VehicleBodyRenderSelector.select(from: [missing, identified], variantCode: nil)

        XCTAssertEqual(picked?.assetId, 3)
    }

    // MARK: - 受控码过滤

    func testExcludesNonMainNonNormalAndOverlay() {
        let wrongView = asset(id: 1, view: "SIDE")
        let wrongState = asset(id: 2, state: "DAMAGED")
        let overlay = asset(id: 3, role: "OVERLAY")
        let good = asset(id: 4, imageUrl: "https://img.example.com/good.png")

        let picked = VehicleBodyRenderSelector.select(from: [wrongView, wrongState, overlay, good], variantCode: nil)

        XCTAssertEqual(picked?.assetId, 4)
    }

    func testOnlyOverlayAssetsYieldNil() {
        let overlay = asset(id: 1, role: "OVERLAY")
        XCTAssertNil(VehicleBodyRenderSelector.select(from: [overlay], variantCode: nil))
    }

    // MARK: - 图片地址合法性

    func testInvalidImageUrlsAreFilteredOut() {
        let empty = asset(id: 1, imageUrl: "")
        let blank = asset(id: 2, imageUrl: "   ")
        let relative = asset(id: 3, imageUrl: "/body/main.png")
        let fileScheme = asset(id: 4, imageUrl: "file:///tmp/main.png")
        let broken = asset(id: 5, imageUrl: "ht tp://img.example.com/a.png")

        XCTAssertNil(VehicleBodyRenderSelector.select(from: [empty, blank, relative, fileScheme, broken],
                                                      variantCode: nil))
    }

    func testHTTPAndHTTPSAreAccepted() {
        let http = asset(id: 1, imageUrl: "http://img.example.com/a.png")
        XCTAssertEqual(VehicleBodyRenderSelector.select(from: [http], variantCode: nil)?.assetId, 1)

        let https = asset(id: 2, imageUrl: "https://img.example.com/a.png")
        XCTAssertEqual(VehicleBodyRenderSelector.select(from: [https], variantCode: nil)?.assetId, 2)
    }

    func testEmptyAssetsYieldNil() {
        XCTAssertNil(VehicleBodyRenderSelector.select(from: [], variantCode: "VARIANT_A"))
    }

    func testCodeComparisonIgnoresWhitespaceAndCase() {
        let asset = VehicleBodyAsset(assetId: 1,
                                     viewCode: " main ",
                                     stateCode: "normal",
                                     assetRole: "full_image",
                                     imageUrl: "https://img.example.com/a.png")
        XCTAssertEqual(VehicleBodyRenderSelector.select(from: [asset], variantCode: nil)?.assetId, 1)
    }
}
