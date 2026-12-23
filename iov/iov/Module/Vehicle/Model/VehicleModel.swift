//
//  VehicleModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class VehicleModel: ObservableObject, VehicleModelStateProtocol {
    @Published var contentState: VehicleTypes.Model.ContentState = .content
    /// 扫码页 fullScreenCover（统一路由前由 VehicleRouter 呈现）
    @Published var showScan = false
    /// 扫码前登录门禁 fullScreenCover
    @Published var showLogin = false
    /// 3D 车模全屏查看页
    @Published var showBodyModel3d = false

    // MARK: - 内容态（IOS-APP-DSN-CR-016：不再依赖本地车辆信息接口）

    // MARK: - 远程操作 / 快照（IOS-APP-DSN-CR-014）

    /// 车控入口 busy（替代原三个非 `@Published` 布尔，D-014-13）
    @Published private(set) var actionBusy: [RemoteActionKind: Bool] = [:]
    /// 操作区视图态（九态渲染结果，中间态一律非成功）
    @Published private(set) var operation: OperationViewState?
    /// 快照视图态（逐字段值 + 采集时间 + 质量；无值即「未知」，**严禁默认值 / mock 冒充**）
    @Published private(set) var snapshot: SnapshotViewState
    /// 快照区块状态
    @Published private(set) var snapshotState: VehicleTypes.Model.SnapshotState = .loading
    /// 限流倒计时终点（701003）：期间入口不可点
    @Published private(set) var rateLimitedUntil: Date?
    /// 车轮询已耗尽（App 停止轮询 ≠ 云端超时：文案为「结果未知」）
    @Published private(set) var remotePollingExhausted: Bool = false
    /// 待二次确认的车控意图
    @Published private(set) var pendingRemoteConfirmation: RemoteControlConfirmation?

    // MARK: - 车体图（IOS-APP-DSN-CR-021）
    /// 车体图地址（manifest 选出的 imageUrl）；nil = 无可展示车体图
    @Published private(set) var bodyImageUrl: String?
    /// 车体图状态（idle / loading / loaded / fallback）
    @Published private(set) var bodyImageState: BodyImageState = .idle
    /// 车体图重载令牌：服务端换包但 `imageUrl` 不变时，用它强制重建图片视图（否则命中 KF 旧位图）
    @Published private(set) var bodyImageReloadToken: Int = 0

    // MARK: - 3D 车模（IOS-APP-DSN-CR-037）
    /// 3D 可用性（仅 available 时显示入口）
    @Published private(set) var bodyModel3dAvailability: BodyModel3dAvailability = .unavailable
    /// usdz 下载状态（idle / loading / loaded / error）
    @Published private(set) var bodyModel3dDownloadState: BodyModel3dDownloadState = .idle

    // MARK: - 绑定 / 关系状态（IOS-APP-DSN-CR-010）

    @Published private(set) var relationshipState: VehicleRelationshipState = .loading
    /// 当前 App 无车机登录状态查询接口，按 unknown 保持（不声称待完成或失败）
    @Published private(set) var loginState: VehicleLoginState = .unknown
    @Published private(set) var bindingOperationState: VehicleBindingOperationState = .idle
    @Published private(set) var bindingSession: VehicleBindingSession?
    @Published private(set) var lastBindingFailure: VehicleBindingFailure?
    @Published private(set) var scanFailure: VehicleBindingFailure?
    /// 结果未知轮询已耗尽（IOS-APP-DSN-CR-011 D-011-3）
    @Published private(set) var pollingExhausted: Bool = false
    /// 会话不可提交原因（IOS-APP-DSN-CR-011 D-011-2）
    @Published private(set) var sessionBlockReason: VehicleBindingSessionBlockReason?
    /// 登录门禁提示（IOS-APP-DSN-CR-011 D-011-1）
    @Published private(set) var loginHint: VehicleBindingLoginHint?
    private(set) var pageContext: VehiclePageContext?

    init(capability: RemoteCapability = RemoteControlCapabilityFallback.capability) {
        snapshot = SnapshotFieldPresenter.make(snapshot: nil, capability: capability)
    }

    /// 扫码失败的动作分类（弹窗按钮据此渲染）
    var scanFailureAction: ScanFailureAction? {
        scanFailure?.scanFailureAction
    }

    var displayState: VehiclePageDisplayState {
        VehiclePageDisplayState.derive(relationship: relationshipState, login: loginState)
    }

    var maskedVin: String? {
        VehicleVinMask.mask(pageContext?.vin ?? bindingSession?.vin)
    }

    /// 限流期间入口是否可用
    func isRateLimited(now: Date = Date()) -> Bool {
        guard let until = rateLimitedUntil else { return false }
        return now < until
    }

    func isBusy(_ kind: RemoteActionKind) -> Bool {
        actionBusy[kind] ?? false
    }
}

// MARK: - Action Protocol

extension VehicleModel: VehicleModelActionProtocol {
    func displayLoading() {
        contentState = .loading
    }

    func displayInfo(text: String, button: String) {
        contentState = .info(text: text)
    }

    func displayError(text: String) {
        contentState = .error(text: text)
    }

    func displayContent() {
        contentState = .content
    }

    func setContext(_ context: VehiclePageContext) {
        pageContext = context
        relationshipState = .loading
        loginState = .unknown
        bindingOperationState = .idle
        bindingSession = nil
        lastBindingFailure = nil
        scanFailure = nil
        pollingExhausted = false
        sessionBlockReason = nil
        // 车体图属于车辆上下文，上下文切换必须清空（不把旧配置的图带到新车辆）
        bodyImageUrl = nil
        bodyImageState = .idle
        // 3D 车模属于车辆上下文：切车重置可用性与下载态，同时关闭 3D 页
        bodyModel3dAvailability = .unavailable
        bodyModel3dDownloadState = .idle
        showBodyModel3d = false
    }

    func resetBodyImage(url: String?, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bodyImageUrl = VehicleBodyImageURL.isValid(url) ? url : nil
        bodyImageState = .idle
    }

    func updateBodyImage(url: String?, state: BodyImageState, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        if let url, VehicleBodyImageURL.isValid(url) {
            bodyImageUrl = url
            bodyImageState = .loaded
            bodyImageReloadToken &+= 1
            return
        }
        // 失败一律回退展示营销图；**保留最近一次真实可用车体图**（真实数据，不是伪造）。
        // 定位变化时 Intent 会先 reset 为 nil，因此旧配置的图不会残留。
        bodyImageState = state == .loading ? .loading : .fallback
    }

    func resetBodyModel3d(context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bodyModel3dAvailability = .unavailable
        bodyModel3dDownloadState = .idle
    }

    func updateBodyModel3dAvailability(_ availability: BodyModel3dAvailability, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bodyModel3dAvailability = availability
        if !availability.isAvailable {
            bodyModel3dDownloadState = .idle
        }
    }

    func updateBodyModel3dDownloadState(_ state: BodyModel3dDownloadState, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bodyModel3dDownloadState = state
    }

    func updateRelationship(_ state: VehicleRelationshipState, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        relationshipState = state
    }

    func updateBindingSession(_ session: VehicleBindingSession?, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bindingSession = session
        if session != nil { scanFailure = nil }
        if session == nil {
            sessionBlockReason = nil
            pollingExhausted = false
        }
    }

    func updateBindingOperation(_ state: VehicleBindingOperationState,
                                failure: VehicleBindingFailure?,
                                context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        bindingOperationState = state
        lastBindingFailure = failure
    }

    func updateScanFailure(_ failure: VehicleBindingFailure?, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        scanFailure = failure
    }

    func clearScanFailure() {
        scanFailure = nil
    }

    func updateSessionBlockReason(_ reason: VehicleBindingSessionBlockReason?, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        sessionBlockReason = reason
    }

    func updatePollingExhausted(_ exhausted: Bool, context: VehiclePageContext) {
        guard isCurrent(context) else { return }
        pollingExhausted = exhausted
    }

    func updateLoginHint(_ hint: VehicleBindingLoginHint?) {
        loginHint = hint
    }

    func updateRemoteConfirmation(_ confirmation: RemoteControlConfirmation?) {
        pendingRemoteConfirmation = confirmation
    }

    /// 迟到响应与切换账号/车辆后的旧响应一律丢弃
    private func isCurrent(_ context: VehiclePageContext) -> Bool {
        guard let pageContext else { return false }
        return pageContext == context
    }
}

// MARK: - 远控状态写入（仅由 Coordinator 调用）

extension VehicleModel: RemoteOperationCoordinatorOutput {

    func coordinatorDidUpdateOperation(_ view: OperationViewState?) {
        operation = view
    }

    func coordinatorDidUpdateSnapshot(_ view: SnapshotViewState) {
        snapshot = view
        snapshotState = view.isEmpty ? .empty : .content
    }

    func coordinatorDidFailSnapshot(_ messageKey: String) {
        // 读取失败：保留旧快照，标注「车况待刷新」
        snapshotState = .failed(messageKey: messageKey)
    }

    func coordinatorDidFail(_ error: RemoteControlError) {
        contentState = .error(text: error.messageKey)
    }

    func coordinatorDidChangeBusy(_ kind: RemoteActionKind, isBusy: Bool) {
        var next = actionBusy
        next[kind] = isBusy
        actionBusy = next
    }

    func coordinatorDidChangeRateLimit(_ until: Date?) {
        rateLimitedUntil = until
    }

    func coordinatorDidShowToast(_ key: String) {
        // 只有 SUCCEEDED（`remote_op_state_succeeded`）会走到这里
        contentState = .info(text: key)
    }

    func coordinatorDidExhaustPolling(_ exhausted: Bool) {
        remotePollingExhausted = exhausted
    }

    func coordinatorDidNoticeAckSlow() {
        // 仅追加提示，不判失败、不落终态
        contentState = .info(text: "remote_op_ack_slow")
    }
}

// MARK: - Route

extension VehicleModel: VehicleModelRouterProtocol {
    func closeScreen() {}
    func routeToScan() {
        showScan = true
    }
    func routeToLogin() {
        showLogin = true
    }
    func routeToBodyModel3d() {
        showBodyModel3d = true
    }
    func dismissBodyModel3d() {
        showBodyModel3d = false
    }
}

extension VehicleTypes.Model {
    enum ContentState {
        case loading
        case content
        case info(text: String)
        case error(text: String)
    }

    enum SnapshotState: Equatable {
        case loading
        case content
        case empty
        case failed(messageKey: String)
    }
}
