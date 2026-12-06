//
//  MyPointsLedgerTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

enum MyPointsLedgerTypes {
    enum Intent {}
    enum Model {

        /// 首屏状态：加载 / 内容 / 首屏错误（已有内容时的错误走 banner，不覆盖列表）
        enum ContentState: Equatable {
            case loading
            case content
            case error(PointsError)
        }

        /// 方向筛选项；`direction == nil` 是客户端「全部」入口。
        struct FilterOption: Identifiable, Equatable {
            let direction: PointsDirection?

            var id: String { direction?.rawValue ?? "__all__" }
            var titleKey: String { PointsPresenter.filterTitleKey(direction) }
        }
    }
}
