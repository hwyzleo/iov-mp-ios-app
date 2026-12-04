//
//  MallAddressDraft.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 收货地址草稿与校验（纯逻辑，便于单测）。
///
/// 口径（IOS-APP-DSN-CR-018 §26.2）：
/// - 省 / 市来自本地 `Provinces` / `Cities` 两级常量与既有地区选择交互；
/// - 区 / 县为文本输入（后端要求 `province/city/district` 三字段非空）；
/// - 后端只做非空与长度校验，客户端提前拦截明显缺失，不臆造行政区划校验。
struct MallAddressDraft: Equatable {
    var receiverName: String = ""
    var phone: String = ""
    var province: String = ""
    var city: String = ""
    var district: String = ""
    var detailAddress: String = ""
    var tag: String = ""
    var isDefault: Bool = false

    static let maxReceiverNameLength = 64
    static let maxPhoneLength = 32
    static let maxRegionLength = 64
    static let maxDetailLength = 255
    static let maxTagLength = 16

    init() {}

    init(address: MallAddressViewState) {
        receiverName = address.receiverName
        phone = address.phone
        province = address.province
        city = address.city
        district = address.district
        detailAddress = address.detailAddress
        tag = address.tag ?? ""
        isDefault = address.isDefault
    }

    /// 校验失败返回文案 key；通过返回 nil
    var validationKey: String? {
        if trimmed(receiverName).isEmpty || trimmed(phone).isEmpty
            || trimmed(province).isEmpty || trimmed(city).isEmpty
            || trimmed(district).isEmpty || trimmed(detailAddress).isEmpty {
            return "mall_address_required"
        }
        if receiverName.count > Self.maxReceiverNameLength
            || phone.count > Self.maxPhoneLength
            || province.count > Self.maxRegionLength
            || city.count > Self.maxRegionLength
            || district.count > Self.maxRegionLength
            || detailAddress.count > Self.maxDetailLength
            || tag.count > Self.maxTagLength {
            return "mall_address_too_long"
        }
        if !Self.isPlausiblePhone(phone) {
            return "mall_address_phone_invalid"
        }
        return nil
    }

    var isValid: Bool { validationKey == nil }

    /// 生成服务端请求体；缺失字段由调用方保证已通过校验
    func makeRequest() -> MallAddressRequest {
        MallAddressRequest(receiverName: trimmed(receiverName),
                           phone: trimmed(phone),
                           province: trimmed(province),
                           city: trimmed(city),
                           district: trimmed(district),
                           detailAddress: trimmed(detailAddress),
                           tag: trimmed(tag).isEmpty ? nil : trimmed(tag),
                           isDefault: isDefault)
    }

    /// 手机号：允许数字、空格、`-`、`+`，长度 5~32（不在客户端做运营商段校验）
    static func isPlausiblePhone(_ raw: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "0123456789 +-")
        guard raw.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return false }
        let digits = raw.filter(\.isNumber)
        return digits.count >= 5 && digits.count <= 20
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
