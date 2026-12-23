//
//  VehicleModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol VehicleModelStateProtocol: ObservableObject {
    var contentState: VehicleTypes.Model.ContentState { get }
    /// 扫码页 fullScreenCover（统一路由前由 VehicleRouter 呈现）
    var showScan: Bool { get set }
    /// 扫码前登录门禁 fullScreenCover
    var showLogin: Bool { get set }
    /// 3D 车模全屏查看页
    var showBodyModel3d: Bool { get set }

    // MARK: 远控（IOS-APP-DSN-CR-014）
    /// 车控入口 busy（提交期间即时禁用 + loading）
    var actionBusy: [RemoteActionKind: Bool] { get }
    /// 操作区视图态（九态渲染唯一结果）
    var operation: OperationViewState? { get }
    /// 快照视图态（逐字段值 + 采集时间 + 质量）
    var snapshot: SnapshotViewState { get }
    /// 快照区块状态（loading / content / empty / failed）
    var snapshotState: VehicleTypes.Model.SnapshotState { get }
    /// 限流倒计时终点（701003）
    var rateLimitedUntil: Date? { get }
    /// 轮询耗尽（保留「结果未知 + 手动刷新」）
    var remotePollingExhausted: Bool { get }
    /// 待二次确认的车控意图（nil = 无）
    var pendingRemoteConfirmation: RemoteControlConfirmation? { get }

    // MARK: 车体图（IOS-APP-DSN-CR-021）
    /// 车体图地址（nil = 无法展示车体图，回退营销图）
    var bodyImageUrl: String? { get }
    /// 车体图状态（idle / loading / loaded / fallback）
    var bodyImageState: BodyImageState { get }
    /// 车体图重载令牌（换包但 URL 不变时强制重建图片视图）
    var bodyImageReloadToken: Int { get }
    /// 3D 车模可用性（false → 不显示入口）
    var bodyModel3dAvailability: BodyModel3dAvailability { get }
    /// 3D usdz 下载 / 加载状态
    var bodyModel3dDownloadState: BodyModel3dDownloadState { get }

    /// 当前账号与选中车辆的关系状态
    var relationshipState: VehicleRelationshipState { get }
    /// 车机登录状态（当前无查询接口，保持 unknown）
    var loginState: VehicleLoginState { get }
    /// 绑定操作状态（与持久关系分离）
    var bindingOperationState: VehicleBindingOperationState { get }
    /// 扫码后待确认的会话（nil 表示无待确认信息）
    var bindingSession: VehicleBindingSession? { get }
    /// 最近一次绑定失败（用于可读提示）
    var lastBindingFailure: VehicleBindingFailure? { get }
    /// 扫码/会话失败（不进入待确认弹层，直接提示）
    var scanFailure: VehicleBindingFailure? { get }
    /// 扫码失败的用户动作分类（重试 / 重新扫码 / 需人工 / 去登录）
    var scanFailureAction: ScanFailureAction? { get }
    /// 结果未知轮询已耗尽（保持结果未知，保留手动刷新）
    var pollingExhausted: Bool { get }
    /// 会话不可提交的原因（nil = 可提交）；仅 SCANNED + 未占用 + 未过期可提交
    var sessionBlockReason: VehicleBindingSessionBlockReason? { get }
    /// 登录门禁提示（未登录扫码 / 登录取消后重新扫码）
    var loginHint: VehicleBindingLoginHint? { get }
    /// 由关系 + 登录派生的页面展示态
    var displayState: VehiclePageDisplayState { get }
    /// 脱敏后的当前车辆 VIN
    var maskedVin: String? { get }

    func isBusy(_ kind: RemoteActionKind) -> Bool
    func isRateLimited(now: Date) -> Bool
}

// MARK: - Intent Action

protocol VehicleModelActionProtocol: MviModelActionProtocol {
    /// 内容就绪（IOS-APP-DSN-CR-016：车况不再依赖旧车辆信息接口）
    func displayContent()
    /// 显示信息
    func displayInfo(text: String, button: String)
    /// 显示错误
    func displayError(text: String)
    /// 设置当前页面上下文（账号 + 车辆 + VIN）
    func setContext(_ context: VehiclePageContext)
    /// 重置车体图（上下文 / 定位变化：先展示已持久化的最近可用图，无则为 nil）
    func resetBodyImage(url: String?, context: VehiclePageContext)
    /// 应用车体图结果（nil = 本次无可用图：状态转 fallback，但保留最近一次真实可用 url）
    func updateBodyImage(url: String?, state: BodyImageState, context: VehiclePageContext)
    /// 重置 3D 车模状态（上下文 / 定位变化：不保留旧配置的入口与下载态）
    func resetBodyModel3d(context: VehiclePageContext)
    /// 更新 3D 可用性（仅当前上下文生效）
    func updateBodyModel3dAvailability(_ availability: BodyModel3dAvailability, context: VehiclePageContext)
    /// 更新 3D usdz 下载状态（仅当前上下文生效）
    func updateBodyModel3dDownloadState(_ state: BodyModel3dDownloadState, context: VehiclePageContext)
    /// 更新关系状态（仅当前上下文生效）
    func updateRelationship(_ state: VehicleRelationshipState, context: VehiclePageContext)
    /// 更新扫码会话（仅当前上下文生效）
    func updateBindingSession(_ session: VehicleBindingSession?, context: VehiclePageContext)
    /// 更新绑定操作状态（仅当前上下文生效）
    func updateBindingOperation(_ state: VehicleBindingOperationState,
                               failure: VehicleBindingFailure?,
                               context: VehiclePageContext)
    /// 更新扫码失败提示（仅当前上下文生效）
    func updateScanFailure(_ failure: VehicleBindingFailure?, context: VehiclePageContext)
    /// 清除扫码失败提示
    func clearScanFailure()
    /// 更新会话不可提交原因（过期 / 已绑定 / 已取消 / 已跳过 / ISSUED / 未知）
    func updateSessionBlockReason(_ reason: VehicleBindingSessionBlockReason?, context: VehiclePageContext)
    /// 更新轮询耗尽状态（仅当前上下文生效）
    func updatePollingExhausted(_ exhausted: Bool, context: VehiclePageContext)
    /// 更新登录门禁提示
    func updateLoginHint(_ hint: VehicleBindingLoginHint?)
    /// 更新待二次确认的车控意图
    func updateRemoteConfirmation(_ confirmation: RemoteControlConfirmation?)
}

// MARK: - Route

protocol VehicleModelRouterProtocol: MviModelRouterProtocol {
    /// 跳转至扫描页
    func routeToScan()
    /// 跳转至登录页（扫码前登录门禁）
    func routeToLogin()
    /// 打开 / 关闭全屏 3D 车模查看页
    func routeToBodyModel3d()
    func dismissBodyModel3d()
}
