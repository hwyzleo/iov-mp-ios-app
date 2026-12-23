//
//  VehicleIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import Combine

class VehicleIntent: MviIntentProtocol {
    private weak var modelAction: VehicleModelActionProtocol?
    private weak var modelRouter: VehicleModelRouterProtocol?
    private let bindingCoordinator: VehicleBindingCoordinator

    // MARK: - 远控编排（IOS-APP-DSN-CR-014 D-014-1）
    /// 一次用户意图的生命周期（提交 → 轮询 / 恢复 → 终态 → 清理）
    private let remoteCoordinator: RemoteOperationCoordinator
    /// 待二次确认的车控意图（高风险动作必须确认）
    private var pendingRemoteConfirm: PendingRemoteSubmit?
    private var startedContext: VehiclePageContext?
    /// 是否已请求过我的车辆列表（用于 VSO 返回 VIN 后自动补全上下文）
    private var didRequestVehicleList = false

    // MARK: - 车体图（IOS-APP-DSN-CR-021 §29.7）
    /// 解析服务（真实链路 + 缓存）；注入以便测试
    private let bodyService: VehicleBodyServiceProtocol
    /// 已经发起过解析的定位维度（相同则不重复请求）
    private var startedBodyLocator: VehicleBodyLocator?
    /// 车体图请求代次：定位变化后丢弃迟到响应
    private var bodyLoadGeneration = 0

    // MARK: - 3D 车模（IOS-APP-DSN-CR-037）
    /// 3D 车模解析/下载服务（真实链路，无 mock 成功实现）
    private let bodyModel3dService: VehicleBodyModel3dServiceProtocol
    /// 已经发起过 3D 解析的定位维度
    private var startedModel3dLocator: VehicleBodyLocator?
    /// 3D 解析代次：上下文 / 定位变化后丢弃迟到响应
    private var model3dResolveGeneration = 0
    /// 3D 下载代次：关闭页面 / 切车后丢弃迟到下载回调
    private var model3dDownloadGeneration = 0
    /// 当前上下文的 3D 可用性（Intent 侧镜像，用于点击入口时校验）
    private var currentModel3dAvailability: BodyModel3dAvailability = .unavailable

    // MARK: - 扫码前登录门禁（IOS-APP-DSN-CR-011 D-011-1）

    private let loginGate: LoginGateProviding
    /// 已扫到但未提交的 qrToken（仅内存、TTL 内有效、不落盘不打日志）
    private let pendingQRTokenStore: PendingQRTokenStore
    /// 本次未登录点击扫码（登录后直接进相机，不弹二次提示）
    private var pendingScanEntry = false
    private var loginStateSubscription: AnyCancellable?

    init(model: VehicleModelActionProtocol & VehicleModelRouterProtocol,
         loginGate: LoginGateProviding = AppLoginGate.shared,
         pendingQRTokenStore: PendingQRTokenStore = PendingQRTokenStore(),
         remoteCoordinator: RemoteOperationCoordinator = RemoteOperationCoordinator(),
         bodyService: VehicleBodyServiceProtocol = AppDependencies.shared.vehicleBodyService,
         bodyModel3dService: VehicleBodyModel3dServiceProtocol = AppDependencies.shared.vehicleBodyModel3dService,
         bindingService: VehicleBindingServiceProtocol = AppDependencies.shared.vehicleBindingService) {
        self.modelAction = model
        self.modelRouter = model
        self.loginGate = loginGate
        self.pendingQRTokenStore = pendingQRTokenStore
        self.bindingCoordinator = VehicleBindingCoordinator(service: bindingService)
        self.remoteCoordinator = remoteCoordinator
        self.bodyService = bodyService
        self.bodyModel3dService = bodyModel3dService
        if let output = model as? RemoteOperationCoordinatorOutput {
            remoteCoordinator.output = output
        }
        bindCoordinator()
        bindLoginState()
    }

    /// 登录态变化 → 自动续跑已扫到的 qrToken（每个登录闭环最多一次）
    private func bindLoginState() {
        loginStateSubscription = loginGate.loginState
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoggedIn in
                guard let self else { return }
                if isLoggedIn {
                    self.onLoginCompleted()
                } else if self.pendingScanEntry || self.pendingQRTokenStore.hasPending {
                    self.onLoginCancelled()
                }
            }
    }

    /// 绑定编排回调 → 页面状态（均回到主线程，且 Model 会再校对上下文）
    private func bindCoordinator() {
        bindingCoordinator.onRelationship = { [weak self] context, state in
            DispatchQueue.main.async {
                self?.modelAction?.updateRelationship(state, context: context)
            }
        }
        bindingCoordinator.onSession = { [weak self] context, session in
            DispatchQueue.main.async {
                self?.modelAction?.updateBindingSession(session, context: context)
            }
        }
        bindingCoordinator.onOperation = { [weak self] context, state in
            DispatchQueue.main.async {
                self?.modelAction?.updateBindingOperation(state,
                                                          failure: self?.bindingCoordinator.lastTransientFailure,
                                                          context: context)
            }
        }
        bindingCoordinator.onScanFailure = { [weak self] context, failure in
            DispatchQueue.main.async {
                self?.modelAction?.updateScanFailure(failure, context: context)
            }
        }
        bindingCoordinator.onSessionBlocked = { [weak self] context, reason in
            DispatchQueue.main.async {
                self?.modelAction?.updateSessionBlockReason(reason, context: context)
            }
        }
        bindingCoordinator.onPolling = { [weak self] context, exhausted in
            DispatchQueue.main.async {
                self?.modelAction?.updatePollingExhausted(exhausted, context: context)
            }
        }
    }
    
    func viewOnAppear() {
        let context = makePageContext()
        // 账号/车辆变化才重新开始；同一页面内保留已确认的绑定结果
        if startedContext != context {
            apply(context)
        } else if bindingCoordinator.context == nil {
            bindingCoordinator.start(context: context)
        }
        // 回到页面：定位维度未变化则零请求（幂等）
        loadBodyImageIfNeeded(for: context)
        loadBodyModel3dIfNeeded(for: context)
        refreshVehicleListIfNeeded()
    }

    /// VSO `myVehicleList` 是 VIN 与车体图定位字段的权威来源。
    /// 本地缺失 VIN、或车体图定位维度不足（旧版本升级后 Realm 中新增字段为空）时补拉一次；
    /// 拿到后由 `onVehicleDataChanged` 触发关系查询与车体图解析。失败不做任何推断。
    private func refreshVehicleListIfNeeded() {
        guard !didRequestVehicleList else { return }
        let context = makePageContext()
        let locator = VehicleManager.shared.getCurrentBodyLocator()
        let missingVin = context.vin == nil
        let missingLocator = !locator.isResolvable
        guard missingVin || missingLocator else { return }
        didRequestVehicleList = true
        AppDependencies.shared.marketingService.getMyVehicleList { result in
            switch result {
            case .success(let response):
                if response.isSuccess, let list = response.data {
                    VehicleManager.shared.update(myVehicleList: list)
                } else {
                    self.didRequestVehicleList = false
                }
            case .failure(let error):
                SafeLog.log("车辆列表补拉失败:", String(describing: error))
                self.didRequestVehicleList = false
            }
        }
    }

    /// VehicleManager 数据变化（典型场景：VSO `myVehicleList` 刚返回 VIN）。
    /// 只处理“当前车已交付且上下文确实变化”的情况，避免批量写库期间的中间态抖动。
    func onVehicleDataChanged() {
        guard VehicleManager.shared.getCurrentVehicle()?.type == .ACTIVATED else { return }
        let context = makePageContext()
        guard context.hasAccountAndVehicle else { return }
        if startedContext != context {
            apply(context)
        } else {
            // 同一车辆上下文内 VSO 可能补全/变更定位字段：仅在定位变化时重新解析
            loadBodyImageIfNeeded(for: context)
            loadBodyModel3dIfNeeded(for: context)
            refreshVehicleListIfNeeded()
        }
    }

    private func apply(_ context: VehiclePageContext) {
        startedContext = context
        // 账号/车辆切换：丢弃待续跑二维码，防跨账号续跑（D-011-1 §3.2）
        pendingQRTokenStore.invalidate()
        modelAction?.setContext(context)
        bindingCoordinator.start(context: context)
        bindRemoteContext(context)
        // IOS-APP-DSN-CR-016：车况只走快照，不再请求本地/旧车辆信息接口
        modelAction?.displayContent()
        // IOS-APP-DSN-CR-021：车体图随上下文建立加载一次
        loadBodyImage(for: context, locator: VehicleManager.shared.getCurrentBodyLocator())
        // IOS-APP-DSN-CR-037：3D 车模并行（非阻塞）解析，与 2D 车体图互不影响
        loadBodyModel3d(for: context, locator: VehicleManager.shared.getCurrentBodyLocator())
    }

    // MARK: - 车体图加载（IOS-APP-DSN-CR-021）

    /// 定位维度变化才重新解析（同一定位零请求）
    private func loadBodyImageIfNeeded(for context: VehiclePageContext) {
        guard !context.vehicleId.isEmpty else { return }
        let locator = VehicleManager.shared.getCurrentBodyLocator()
        guard startedBodyLocator != locator else { return }
        loadBodyImage(for: context, locator: locator)
    }

    /// 决策 1B：缓存命中先出图（不闪回营销图），随后仍后台请求刷新；失败保留最近一次真实可用图。
    private func loadBodyImage(for context: VehiclePageContext, locator: VehicleBodyLocator) {
        startedBodyLocator = locator
        bodyLoadGeneration &+= 1
        let generation = bodyLoadGeneration
        let vehicleId = context.vehicleId

        // 先展示已持久化的最近可用图（不允许伪造：无则 nil）
        let persisted = VehicleManager.shared.getCurrentBodyImageUrl()
        modelAction?.resetBodyImage(url: persisted, context: context)

        guard locator.isResolvable else {
            // c 路径：不发请求，直接回退营销图。日志只记录「哪些维度缺失」，不打印业务值。
            SafeLog.log("车体图定位不足（不发请求）:",
                        "configuration=\(locator.configurationCode != nil)",
                        "model=\(locator.modelCode != nil)",
                        "bodyColor=\(locator.bodyColorOptionCode != nil)")
            modelAction?.updateBodyImage(url: nil, state: .fallback, context: context)
            return
        }

        modelAction?.updateBodyImage(url: persisted, state: .loading, context: context)

        bodyService.cachedBodyImage(for: vehicleId, locator: locator) { [weak self] cached in
            guard let self, generation == self.bodyLoadGeneration else { return }
            if let cached {
                self.modelAction?.updateBodyImage(url: cached, state: .loaded, context: context)
            }
            self.bodyService.resolveBodyRender(vehicle: locator, vehicleId: vehicleId) { [weak self] result in
                guard let self, generation == self.bodyLoadGeneration else { return }
                switch result {
                case let .loaded(url):
                    VehicleManager.shared.updateBodyImageUrl(vehicleId: vehicleId, bodyImageUrl: url)
                    self.modelAction?.updateBodyImage(url: url, state: .loaded, context: context)
                case .fallback:
                    // 本次无更新数据：状态转回退，但保留最近一次真实可用图（模型层策略）
                    self.modelAction?.updateBodyImage(url: nil, state: .fallback, context: context)
                }
            }
        }
    }

    // MARK: - 3D 车模加载（IOS-APP-DSN-CR-037）

    /// 定位维度变化才重新解析（同一定位零请求）
    private func loadBodyModel3dIfNeeded(for context: VehiclePageContext) {
        guard !context.vehicleId.isEmpty else { return }
        let locator = VehicleManager.shared.getCurrentBodyLocator()
        guard startedModel3dLocator != locator else { return }
        loadBodyModel3d(for: context, locator: locator)
    }

    /// 解析 3D 可用性（不阻塞 2D 车体图；失败一律 unavailable → 不显示入口）
    private func loadBodyModel3d(for context: VehiclePageContext, locator: VehicleBodyLocator) {
        startedModel3dLocator = locator
        model3dResolveGeneration &+= 1
        model3dDownloadGeneration &+= 1
        let generation = model3dResolveGeneration
        currentModel3dAvailability = .unavailable
        modelAction?.resetBodyModel3d(context: context)

        guard locator.model3dRequest != nil else { return }
        bodyModel3dService.resolveAvailability(vehicle: locator) { [weak self] availability in
            let apply = { [weak self] in
                guard let self, generation == self.model3dResolveGeneration else { return }
                self.currentModel3dAvailability = availability
                self.modelAction?.updateBodyModel3dAvailability(availability, context: context)
            }
            if Thread.isMainThread {
                apply()
            } else {
                DispatchQueue.main.async(execute: apply)
            }
        }
    }

    private func startBodyModel3dDownload(asset: BodyModel3dAsset, context: VehiclePageContext) {
        model3dDownloadGeneration &+= 1
        let generation = model3dDownloadGeneration
        modelAction?.updateBodyModel3dDownloadState(.loading, context: context)
        bodyModel3dService.downloadUsdz(for: .available(asset)) { [weak self] state in
            let apply = { [weak self] in
                guard let self, generation == self.model3dDownloadGeneration else { return }
                self.modelAction?.updateBodyModel3dDownloadState(state, context: context)
            }
            if Thread.isMainThread {
                apply()
            } else {
                DispatchQueue.main.async(execute: apply)
            }
        }
    }

    /// 当前账号 + 当前选中车辆 + 可得的 VIN
    private func makePageContext() -> VehiclePageContext {
        let accountId = UserManager.getUser()?.userId ?? ""
        let vehicleId = VehicleManager.shared.getCurrentVehicleId() ?? ""
        // 只有合法 VIN 才可作为关系查询上下文；非法/缺失按未知处理
        let rawVin = VehicleVin.normalize(VehicleManager.shared.getCurrentVin())
        let vin = VehicleVin.isValid(rawVin) ? rawVin : nil
        return VehiclePageContext(accountId: accountId, vehicleId: vehicleId, vin: vin)
    }

    /// 远控上下文与页面上下文对齐（代次变化即停轮询、清空旧快照）
    private func bindRemoteContext(_ context: VehiclePageContext) {
        let remote = RemoteControlPageContext(accountId: context.accountId,
                                              vehicleId: context.vehicleId,
                                              vin: context.vin)
        remoteCoordinator.bind(context: remote)
        remoteCoordinator.loadSnapshot()
    }
}

extension VehicleIntent: VehicleIntentProtocol {
    func onTapScan() {
        // D-011-1：未登录先登录，不进入相机、不发任何请求
        guard loginGate.isLoggedIn else {
            pendingScanEntry = true
            modelAction?.updateLoginHint(.loginRequired)
            modelRouter?.routeToLogin()
            return
        }
        pendingScanEntry = false
        modelAction?.updateLoginHint(nil)
        modelRouter?.routeToScan()
    }

    func onScanResult(payload: String) {
        // 相机流程中登录态失效（后台被清/退出）：暂存二维码，登录后续跑
        guard loginGate.isLoggedIn else {
            pendingQRTokenStore.store(payload)
            pendingScanEntry = false
            modelAction?.updateLoginHint(.loginRequired)
            modelRouter?.routeToLogin()
            return
        }
        bindingCoordinator.beginScan(qrToken: payload)
    }

    func onLoginCompleted() {
        modelAction?.updateLoginHint(nil)
        if let token = pendingQRTokenStore.take() {
            pendingScanEntry = false
            // 自动续跑一次，用户无需重扫
            bindingCoordinator.beginScan(qrToken: token)
            return
        }
        if pendingScanEntry {
            pendingScanEntry = false
            modelRouter?.routeToScan()
        }
    }

    func onLoginCancelled() {
        let hadPending = pendingQRTokenStore.hasPending
        pendingQRTokenStore.invalidate()
        pendingScanEntry = false
        guard hadPending else { return }
        modelAction?.updateLoginHint(.rescanRequired)
    }

    func onTapRetryScan() {
        modelAction?.clearScanFailure()
        // 复用同一次 qrToken（服务端扫码认领幂等，不新建幂等键）
        if !bindingCoordinator.retryScan() {
            modelRouter?.routeToScan()
        }
    }

    func onTapScanLogin() {
        modelAction?.clearScanFailure()
        modelRouter?.routeToLogin()
    }

    func onTapRescan() {
        modelAction?.clearScanFailure()
        if loginGate.isLoggedIn {
            modelRouter?.routeToScan()
        } else {
            modelRouter?.routeToLogin()
        }
    }

    func onDismissLoginHint() {
        modelAction?.updateLoginHint(nil)
    }

    func onScenePhaseChange(isActive: Bool) {
        // 后台立即停止轮询（INV-014-9 ④）；`.inactive`（控制中心 / 来电）不打断
        remoteCoordinator.handleScenePhase(isActive: isActive)
        guard !isActive else {
            // 回前台：按 operationId 对未终态操作各查一次（推送仅提示，不解析 extras）
            onAppBecomeActive()
            return
        }
        // 后台停止自动恢复；回前台不自动重启（仅保留手动刷新）
        bindingCoordinator.pausePolling()
    }

    func onTapRefreshBinding() {
        if startedContext?.vin == nil || !VehicleManager.shared.getCurrentBodyLocator().isResolvable {
            // VIN / 车体图定位仍缺失时先补拉车辆列表，再按当前上下文重试
            didRequestVehicleList = false
            refreshVehicleListIfNeeded()
        }
        bindingCoordinator.refreshRelationship()
    }

    func onConfirmBinding() {
        bindingCoordinator.confirm()
    }

    func onTapRefreshBindingResult() {
        bindingCoordinator.refreshBindingResult()
    }

    func onDismissBindingSheet() {
        bindingCoordinator.dismissBindingSheet()
    }

    func onDismissScanFailure() {
        modelAction?.clearScanFailure()
    }

    func onTapOrderDetail() {
        let orderNo = VehicleManager.shared.getCurrentVehicleId() ?? ""
        guard !orderNo.isEmpty else { return }
        // 650/900 复用既有「已提车」只读详情页
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: orderNo, initialView: .delivered)))
    }

    // MARK: - 远程操作（IOS-APP-DSN-CR-014 §5.1）

    /// 上锁：真实提交（`LOCK`）；契约未要求二次确认，但提交期间入口禁用
    func onTapLock() {
        submitRemoteControl(kind: .lock, type: .lock, requiresConfirmation: false)
    }

    /// 解锁：高风险动作，必须二次确认（Q-014-4 初定 UNLOCK / WINDOW_OPEN 必确认）
    func onTapUnlock() {
        submitRemoteControl(kind: .lock, type: .unlock, requiresConfirmation: true)
    }

    /// 车窗：**P1/P2 · TBD-P12** —— 目标口径·待需求细化（§22.7.3 含 TC-014-26）。
    /// 本期只渲染入口：不生成 `targets[]`、不做参数交互、**不调接口**。
    func onTapWindow(action: VehicleWindowAction) {
        guard ensureRemotePrecondition(kind: .window) else { return }
        modelAction?.displayInfo(text: VehicleRemoteTodo.tbdP12WindowKey, button: "")
    }

    /// 寻车：真实提交（`FIND_VEHICLE`）
    func onTapFind() {
        submitRemoteControl(kind: .find, type: .findVehicle, requiresConfirmation: false)
    }

    /// 空调：**P1/P2 · TBD-P12** —— 参数级校验矩阵（§22.5.3）待需求细化。
    /// 本期只渲染入口：不传 `parameters`、**不调接口**。
    func onTapClimate(action: VehicleClimateAction) {
        guard ensureRemotePrecondition(kind: .climate) else { return }
        modelAction?.displayInfo(text: VehicleRemoteTodo.tbdP12ClimateKey, button: "")
    }

    /// 刷新车况快照：`POST status/refresh`（202 + operationId）→ 随后读取一次 `GET status`
    func onTapRefreshSnapshot() {
        guard ensureRemotePrecondition(kind: .refresh) else { return }
        remoteCoordinator.refreshSnapshot(requestedFields: nil)
    }

    /// 刷新操作结果：**只发 `GET /operations`，零 `POST`**
    func onTapRefreshOperation() {
        remoteCoordinator.refreshCurrentOperation()
    }

    /// 冷启动 / 回前台：对未终态上下文按 operationId 各查一次
    func onAppBecomeActive() {
        remoteCoordinator.resumeOnAppActive()
    }

    // MARK: 前置校验与提交

    /// ① 登录态 ② 上下文（账号 / 车辆 / 合法 VIN）③ 非 busy ④ 未限流 ⑤ 能力门禁在协调器内判定
    private func ensureRemotePrecondition(kind: RemoteActionKind) -> Bool {
        guard loginGate.isLoggedIn else {
            modelAction?.displayError(text: "remote_op_authentication_required")
            modelRouter?.routeToLogin()
            return false
        }
        guard let context = startedContext, context.hasAccountAndVehicle,
              let vin = context.vin, VehicleVin.isValid(vin) else {
            modelAction?.displayError(text: "remote_op_invalid_request")
            return false
        }
        if remoteCoordinator.isBusy(kind) { return false }
        if let until = remoteCoordinator.rateLimitedUntil, Date() < until { return false }
        return true
    }

    private func submitRemoteControl(kind: RemoteActionKind,
                                     type: RemoteOperationType,
                                     requiresConfirmation: Bool,
                                     targets: [TargetVo]? = nil,
                                     requestedFields: [String]? = nil,
                                     parameters: RemoteOperationParametersDTO? = nil) {
        guard ensureRemotePrecondition(kind: kind) else { return }
        guard remoteCoordinator.isOperationEnabled(type) else {
            modelAction?.displayError(text: RemoteControlError.capabilityUnsupported.messageKey)
            return
        }
        // 二次确认：脱敏 VIN + 目标动作（禁止「一键全开」类无确认批量操作）
        if requiresConfirmation {
            pendingRemoteConfirm = PendingRemoteSubmit(kind: kind,
                                                       type: type,
                                                       targets: targets,
                                                       requestedFields: requestedFields,
                                                       parameters: parameters)
            let maskedVin = VehicleVinMask.mask(startedContext?.vin) ?? "-"
            modelAction?.updateRemoteConfirmation(RemoteControlConfirmation(type: type, maskedVin: maskedVin))
            return
        }
        performSubmit(kind: kind, type: type, targets: targets, requestedFields: requestedFields, parameters: parameters)
    }

    private func performSubmit(kind: RemoteActionKind,
                               type: RemoteOperationType,
                               targets: [TargetVo]?,
                               requestedFields: [String]?,
                               parameters: RemoteOperationParametersDTO?) {
        remoteCoordinator.submit(kind: kind,
                                 operationType: type,
                                 targets: targets,
                                 requestedFields: requestedFields,
                                 parameters: parameters)
    }

    /// 确认：确认即「同一意图」，复用同一幂等键（不重复生成）
    func onConfirmRemoteControl() {
        guard let pending = pendingRemoteConfirm else { return }
        pendingRemoteConfirm = nil
        modelAction?.updateRemoteConfirmation(nil)
        performSubmit(kind: pending.kind,
                      type: pending.type,
                      targets: pending.targets,
                      requestedFields: pending.requestedFields,
                      parameters: pending.parameters)
    }

    /// 取消：零请求、零状态变更、不消耗幂等键
    func onCancelRemoteControl() {
        pendingRemoteConfirm = nil
        modelAction?.updateRemoteConfirmation(nil)
    }

    // MARK: - 3D 车模入口（IOS-APP-DSN-CR-037）

    /// 点击「3D」图标：仅在 available 时打开全屏 3D 查看页并开始下载/读缓存（已缓存则即时 loaded）
    func onTapBodyModel3d() {
        guard case let .available(asset) = currentModel3dAvailability else { return }
        let context = startedContext ?? makePageContext()
        modelRouter?.routeToBodyModel3d()
        startBodyModel3dDownload(asset: asset, context: context)
    }

    /// 3D 页内可重试错误态：重新按原可用性下载（服务层处理缓存与重签）
    func onRetryBodyModel3dDownload() {
        guard case let .available(asset) = currentModel3dAvailability else { return }
        let context = startedContext ?? makePageContext()
        startBodyModel3dDownload(asset: asset, context: context)
    }

    /// 关闭 3D 页：丢弃迟到下载回调并回到 2D 爱车页
    func onDismissBodyModel3d() {
        model3dDownloadGeneration &+= 1
        let context = startedContext ?? makePageContext()
        modelAction?.updateBodyModel3dDownloadState(.idle, context: context)
        modelRouter?.dismissBodyModel3d()
    }
}

/// 待二次确认的提交参数（确认前不发请求）
private struct PendingRemoteSubmit {
    var kind: RemoteActionKind
    var type: RemoteOperationType
    var targets: [TargetVo]?
    var requestedFields: [String]?
    var parameters: RemoteOperationParametersDTO?
}
