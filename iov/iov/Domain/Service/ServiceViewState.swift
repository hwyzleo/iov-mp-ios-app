//
//  ServiceViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

// MARK: - 目标 / 图标

/// 服务入口目标（判别联合）；未知 target 走 `.unknown`（忽略不跳转），结构非法走 `.invalid`。
enum ServiceTargetViewState: Equatable {
    case native(routeCode: String, params: [String: String])
    case h5(URL)
    case none
    case unknown
    case invalid
}

/// 服务入口图标（仅白名单资源 key 或合法 https 图片地址；其余 `.none`）。
enum ServiceIconViewState: Equatable {
    case resourceKey(String)
    case imageURL(URL)
    case none
}

// MARK: - 条目 / 组件

struct ServiceItemViewState: Identifiable, Equatable {
    let id: String
    let entryKey: String
    let sortNo: Int
    let titleKey: String?
    let subtitleKey: String?
    let icon: ServiceIconViewState
    let target: ServiceTargetViewState
    let badge: String?
    let loginRequired: Bool
    /// 仅 `SERVICE_BANNER` 使用（已校验 https，非法已过滤该帧）
    let imageURL: URL?
}

enum ServiceComponentContentViewState: Equatable {
    /// `SERVICE_GRID`：列数仅 2/3/4，非法回退 4
    case grid(columns: Int, items: [ServiceItemViewState])
    /// `SERVICE_BANNER`：轮播间隔 3...10 秒，缺省/非法回退 5；items 已过滤非法图
    case banner(intervalSeconds: Int, items: [ServiceItemViewState])
    /// `SERVICE_NOTICE`：纯展示 titleKey + bodyKey，无 items
    case notice(bodyKey: String?)
    /// `SERVICE_ENERGY`：组件层零条目，能源配置平铺字段；动态数据由能源组件自身加载
    case energy(ServiceEnergyConfig)
    /// `SERVICE_AFTER_SALES`：组件层零条目，售后配置平铺字段（图片 / 四目标 / 半径）；动态数据由售后组件自身加载
    case afterSales(ServiceAfterSalesConfig)
}

struct ServiceComponentViewState: Identifiable, Equatable {
    let id: String
    let sortNo: Int
    let titleKey: String?
    let content: ServiceComponentContentViewState
    /// 原始 type（仅诊断 / 缓存策略判定，不直接展示）
    let rawType: String?
    /// 预留动态数据组件 seam：为 true 时禁用 ETag/304
    let isDynamicData: Bool

    /// 是否存在可渲染内容（未知 / 空条目组件不参与页面空态判定）
    var hasRenderableContent: Bool {
        switch content {
        case let .grid(_, items):
            return !items.isEmpty
        case let .banner(_, items):
            return !items.isEmpty
        case let .notice(bodyKey):
            return titleKey != nil || bodyKey != nil
        case .energy, .afterSales:
            return true
        }
    }
}

// MARK: - 页面

struct ServicePageViewState: Equatable {
    let schemaVersion: Int?
    let pageCode: String?
    let releaseId: String
    let publishedAt: Date?
    let components: [ServiceComponentViewState]
    /// 响应中任一组件为动态数据组件（含未知动态类型）→ 禁用 ETag / 304
    let hasDynamicDataComponent: Bool

    /// 是否存在可渲染组件（未知组件 / visible=false 已被忽略）
    var hasRenderableComponent: Bool {
        components.contains { $0.hasRenderableContent }
    }

    static let empty = ServicePageViewState(schemaVersion: 1,
                                            pageCode: "SERVICE",
                                            releaseId: "",
                                            publishedAt: nil,
                                            components: [],
                                            hasDynamicDataComponent: false)
}

/// 兼容任务书 `ServiceViewState` 命名
typealias ServiceViewState = ServicePageViewState

// MARK: - 加载结果

/// 页面数据来源：网络 / 最近缓存 / 内置默认配置
enum ServicePageSource: Equatable {
    case network
    case cache
    case defaultConfig
}

/// 服务层一次加载结果：
/// - `failure != nil` 表示当前页面是通过兜底（缓存 / 默认配置）返回；
/// - `isNotModified` 表示 HTTP 304 命中同上下文同版本缓存。
struct ServicePageLoadOutcome: Equatable {
    let page: ServicePageViewState
    let source: ServicePageSource
    let failure: ServiceFailure?
    let isNotModified: Bool
    let context: ServicePageContext
    /// 本次加载命中的 ETag（如发出条件请求）
    let etag: String?

    init(page: ServicePageViewState,
         source: ServicePageSource,
         failure: ServiceFailure? = nil,
         isNotModified: Bool = false,
         context: ServicePageContext,
         etag: String? = nil) {
        self.page = page
        self.source = source
        self.failure = failure
        self.isNotModified = isNotModified
        self.context = context
        self.etag = etag
    }
}
