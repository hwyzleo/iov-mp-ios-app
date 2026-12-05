//
//  VehicleBodyRenderSelector.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  车体图选图规则（IOS-APP-DSN-CR-021 §29.5.2）——**唯一选图入口**，纯逻辑、无网络无 UI。
//
//  MDM 资源包按 Model+Color 发布，包含该颜色下所有 variant 的资产，不筛选会显示错版本：
//  1) 只保留 viewCode == MAIN ∧ stateCode == NORMAL ∧ assetRole == FULL_IMAGE；
//  2) 过滤 imageUrl 为空 / 非法 URL / 非 http(s)；
//  3) 优先 variantCode 与本车 variantCode 精确相等（本车为 nil 时跳过本步）；
//  4) 其次 variantCode 为空的通用资产；
//  5) 仍无则回到第 2 步结果，按 assetId **数值**升序取第一张（确定性兜底）；
//  6) 第 2 步结果为空 → nil（不伪造）。
//
//  二期 seam：状态层 / 叠加层只扩展本类型，View 与模型不感知。
//

import Foundation

enum VehicleBodyRenderSelector {

    static func select(from assets: [VehicleBodyAsset], variantCode: String?) -> VehicleBodyAsset? {
        // 1) 三个受控码筛选 + 2) 图片地址过滤
        let candidates = assets.filter(isRenderable).filter { VehicleBodyImageURL.isValid($0.imageUrl) }
        guard !candidates.isEmpty else { return nil }

        // 3) 本车 variantCode 精确命中
        if let own = VehicleBodyLocator.normalized(variantCode) {
            let exact = candidates.filter { VehicleBodyLocator.normalized($0.variantCode) == own }
            if let matched = sortedByAssetId(exact).first { return matched }
        }

        // 4) 通用资产（variantCode 缺失）
        let generic = candidates.filter { VehicleBodyLocator.normalized($0.variantCode) == nil }
        if let matched = sortedByAssetId(generic).first { return matched }

        // 5) 确定性兜底
        return sortedByAssetId(candidates).first
    }

    // MARK: - 规则片段

    private static func isRenderable(_ asset: VehicleBodyAsset) -> Bool {
        codeEquals(asset.viewCode, "MAIN")
            && codeEquals(asset.stateCode, "NORMAL")
            && codeEquals(asset.assetRole, "FULL_IMAGE")
    }

    private static func codeEquals(_ raw: String?, _ expected: String) -> Bool {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), !value.isEmpty else {
            return false
        }
        return value == expected
    }

    /// assetId 为 MDM 实际下发的 Long：按数值升序（字符串排序会让 "10" < "9"），
    /// 完全同号时以 imageUrl 兜底保证结果稳定。
    private static func sortedByAssetId(_ assets: [VehicleBodyAsset]) -> [VehicleBodyAsset] {
        assets.sorted { lhs, rhs in
            let left = lhs.assetId ?? Int64.max
            let right = rhs.assetId ?? Int64.max
            if left != right { return left < right }
            return (lhs.imageUrl ?? "") < (rhs.imageUrl ?? "")
        }
    }
}
