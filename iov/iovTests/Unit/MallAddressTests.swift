//
//  MallAddressTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
@testable import iov

/// TC-018-9 / TC-018-10：地址校验、省市区输出、默认规则与脱敏展示。
final class MallAddressTests: XCTestCase {

    private var service: FakeMallService!

    override func setUp() {
        super.setUp()
        service = FakeMallService()
    }

    override func tearDown() {
        service = nil
        super.tearDown()
    }

    // MARK: - 草稿校验

    func testDraftRequiresAllMandatoryFields() {
        var draft = MallAddressDraft()
        XCTAssertEqual(draft.validationKey, "mall_address_required")

        draft.receiverName = "张三"
        draft.phone = "13800001234"
        draft.province = "北京市"
        draft.city = "北京市"
        draft.district = "朝阳区"
        XCTAssertEqual(draft.validationKey, "mall_address_required")

        draft.detailAddress = "某路 1 号"
        XCTAssertNil(draft.validationKey)
        XCTAssertTrue(draft.isValid)
    }

    func testDraftRejectsInvalidPhoneAndOverlongInput() {
        var draft = validDraft()
        draft.phone = "abc"
        XCTAssertEqual(draft.validationKey, "mall_address_phone_invalid")

        draft = validDraft()
        draft.receiverName = String(repeating: "名", count: 65)
        XCTAssertEqual(draft.validationKey, "mall_address_too_long")

        draft = validDraft()
        draft.phone = "123456789012345678901"
        XCTAssertEqual(draft.validationKey, "mall_address_phone_invalid")
    }

    func testDraftProducesTrimmedRequestAndOmitsEmptyTag() {
        var draft = validDraft()
        draft.receiverName = "  张三  "
        draft.tag = "   "
        let request = draft.makeRequest()

        XCTAssertEqual(request.receiverName, "张三")
        XCTAssertNil(request.tag)
        XCTAssertEqual(request.province, "北京市")
        XCTAssertEqual(request.district, "朝阳区")
        XCTAssertEqual(request.isDefault, false)
    }

    // MARK: - 展示映射

    func testAddressMappingKeepsServerOrderAndComposesFullAddress() {
        let list = MallViewStateMapper.addresses([
            decodeMall(MallAddress.self, from: mallAddressJSON("a-1", isDefault: true)),
            decodeMall(MallAddress.self, from: mallAddressJSON("a-2", province: "上海市", city: "上海市",
                                                               district: "浦东新区", detailAddress: "某路 2 号",
                                                               tag: " ", isDefault: false))
        ])

        XCTAssertEqual(list.map(\.addressId), ["a-1", "a-2"])
        XCTAssertTrue(list[0].isDefault == true)
        XCTAssertEqual(list[1].regionText, "上海市 上海市 浦东新区")
        XCTAssertEqual(list[1].fullAddress, "上海市 上海市 浦东新区 某路 2 号")
        XCTAssertNil(list[1].displayTag)
        XCTAssertEqual(list[0].displayTag, "家")
        // 服务端已脱敏，页面不得再拼接或还原原文
        XCTAssertEqual(list[0].phone, "138****1234")
    }

    // MARK: - 意图

    func testCreateAddressCallsServiceWithDraft() {
        let model = AddressPageModel()
        let intent = AddressPageIntent(model: model, service: service)
        service.addressesResult = .success([])
        service.createAddressResult = .success(decodeMall(MallAddress.self, from: mallAddressJSON("a-1")))

        intent.viewOnAppear()
        var saved = false
        intent.save(addressId: nil, request: validDraft().makeRequest()) { saved = $0 }

        XCTAssertTrue(saved)
        XCTAssertEqual(service.createAddressCalls.count, 1)
        XCTAssertEqual(service.createAddressCalls.first?.district, "朝阳区")
    }

    func testUpdateAddressUsesAddressId() {
        let model = AddressPageModel()
        let intent = AddressPageIntent(model: model, service: service)
        service.addressesResult = .success([])
        service.updateAddressResult = .success(decodeMall(MallAddress.self, from: mallAddressJSON("a-1")))

        intent.viewOnAppear()
        intent.save(addressId: "a-1", request: validDraft().makeRequest()) { _ in }

        XCTAssertEqual(service.updateAddressCalls.first?.addressId, "a-1")
        XCTAssertTrue(service.createAddressCalls.isEmpty)
    }

    func testDeleteAndSetDefaultCallService() {
        let model = AddressPageModel()
        let intent = AddressPageIntent(model: model, service: service)
        service.addressesResult = .success([decodeMall(MallAddress.self, from: mallAddressJSON("a-1"))])
        service.deleteAddressResult = .success(MallAddressDeleteResult(addressId: "a-1", hasDefault: false))
        service.setDefaultAddressResult = .success(decodeMall(MallAddress.self, from: mallAddressJSON("a-1", isDefault: true)))

        intent.viewOnAppear()
        intent.onDelete(addressId: "a-1")
        intent.onSetDefault(addressId: "a-1")

        XCTAssertEqual(service.deleteAddressCalls, ["a-1"])
        XCTAssertEqual(service.setDefaultCalls, ["a-1"])
    }

    func testDeleteFailureShowsErrorAndReloadsWhenMissing() {
        let model = AddressPageModel()
        let intent = AddressPageIntent(model: model, service: service)
        service.addressesResult = .success([decodeMall(MallAddress.self, from: mallAddressJSON("a-1"))])
        service.deleteAddressResult = .failure(.addressNotFound)

        intent.viewOnAppear()
        intent.onDelete(addressId: "a-1")

        XCTAssertEqual(model.presentationError, .addressNotFound)
        XCTAssertEqual(model.addresses.count, 1)
    }

    func testDeleteResultDecodesHasDefault() {
        let result = decodeMall(MallAddressDeleteResult.self, from: ["addressId": "a-1", "hasDefault": true])
        XCTAssertEqual(result.hasDefault, true)
    }

    // MARK: - 工具

    private func validDraft() -> MallAddressDraft {
        var draft = MallAddressDraft()
        draft.receiverName = "张三"
        draft.phone = "13800001234"
        draft.province = "北京市"
        draft.city = "北京市"
        draft.district = "朝阳区"
        draft.detailAddress = "某路 1 号"
        draft.tag = "家"
        return draft
    }
}
