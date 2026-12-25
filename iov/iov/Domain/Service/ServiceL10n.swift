//
//  ServiceL10n.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// 服务页文案 key 解析：缺失 / 非法 / 未登记 key 一律回落兜底文案，绝不显示原始 key。
enum ServiceL10n {

    /// key 格式白名单：小写字母 / 数字 / 下划线，长度 1...512（对齐 CMS 文案 key 约束）
    static func isValidKeyFormat(_ key: String?) -> Bool {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty, key.count <= 512 else {
            return false
        }
        return key.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 97 && scalar.value <= 122)
                || (scalar.value >= 48 && scalar.value <= 57)
                || scalar.value == 95
        }
    }

    /// 本地化查询；key 不存在时返回 `nil`（不把 key 本身当作文案返回）
    static func optionalText(for key: String?) -> String? {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines),
              isValidKeyFormat(key) else {
            return nil
        }
        let value = Bundle.main.localizedString(forKey: key, value: nil, table: "Localizable")
        guard !value.isEmpty, value != key else { return nil }
        return value
    }

    /// 必选文案：key 非法 / 缺失时回退 fallbackKey 的本地化值；fallback 仍缺失则返回空串（不显示原始 key）
    static func text(for key: String?, fallbackKey: String) -> String {
        if let value = optionalText(for: key) {
            return value
        }
        return optionalText(for: fallbackKey) ?? ""
    }

    /// 直接按 key 取本地化值；缺失时返回空串（不显示原始 key）
    static func localized(_ key: String) -> String {
        optionalText(for: key) ?? ""
    }
}
