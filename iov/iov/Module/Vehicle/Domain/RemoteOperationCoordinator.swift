//
//  RemoteOperationCoordinator.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  一次用户意图的生命周期（IOS-APP-DSN-CR-014 §5 / D-014-1）：
//  提交 → 记录上下文 → 轮询 / 恢复 → 终态 → 清理；所有停止条件集中于此。
//
//  铁律：
//  - 一个用户意图一个幂等键，重试复用；`401110` 终止本次意图且**不换键**；
//  - 响应丢失 / 重启 / 网络恢复 → **先按 operationId 查原操作**，禁止盲目重发；
//  - App 停止轮询 ≠ 云端超时；
//  - 车况只有快照一个事实源：终态后只读取一次 `GET status`，**不本地改写**任何字段。
//

import Foundation

// MARK: - 上下文与动作

/// 车控入口分类（busy 粒度）
enum RemoteActionKind: String, CaseIterable, Equatable {
    case lock
    case window
    case find
    case climate
    case refresh
}

/// 页面上下文代次（accountId / vehicleId / vin 任一变化即换代）
struct RemoteControlPageContext: Equatable {
    var accountId: String
    var vehicleId: String
    var vin: String?

    var isolationKey: String { "\(accountId)|\(vehicleId)|\(vin ?? "-")" }

    var accountOwner: String? { RemoteAccountOwnerHasher.hash(accountId: accountId) }

    var normalizedVin: String? {
        guard let vin = VehicleVin.normalize(vin), VehicleVin.isValid(vin) else { return nil }
        return vin
    }

    var hasAccountAndVehicle: Bool { !accountId.isEmpty && !vehicleId.isEmpty }
}

/// 协调器对外输出（视图层只消费这些事件，不判码）
protocol RemoteOperationCoordinatorOutput: AnyObject {
    func coordinatorDidUpdateOperation(_ view: OperationViewState?)
    func coordinatorDidUpdateSnapshot(_ view: SnapshotViewState)
    func coordinatorDidFailSnapshot(_ messageKey: String)
    func coordinatorDidFail(_ error: RemoteControlError)
    func coordinatorDidChangeBusy(_ kind: RemoteActionKind, isBusy: Bool)
    func coordinatorDidChangeRateLimit(_ until: Date?)
    func coordinatorDidShowToast(_ key: String)
    func coordinatorDidExhaustPolling(_ exhausted: Bool)
    func coordinatorDidNoticeAckSlow()
}

extension RemoteOperationCoordinatorOutput {
    func coordinatorDidUpdateOperation(_ view: OperationViewState?) {}
    func coordinatorDidUpdateSnapshot(_ view: SnapshotViewState) {}
    func coordinatorDidFailSnapshot(_ messageKey: String) {}
    func coordinatorDidFail(_ error: RemoteControlError) {}
    func coordinatorDidChangeBusy(_ kind: RemoteActionKind, isBusy: Bool) {}
    func coordinatorDidChangeRateLimit(_ until: Date?) {}
    func coordinatorDidShowToast(_ key: String) {}
    func coordinatorDidExhaustPolling(_ exhausted: Bool) {}
    func coordinatorDidNoticeAckSlow() {}
}

// MARK: - 协调器

final class RemoteOperationCoordinator {

    // MARK: 依赖（全部可注入，便于纯逻辑单测）

    private let remoteService: RemoteControlServiceProtocol
    private let snapshotService: StatusSnapshotServiceProtocol
    private let store: RemoteOperationContextStoring
    private let scheduler: PollerScheduling
    private let now: () -> Date
    private let makeIdempotencyKey: () -> String

    weak var output: RemoteOperationCoordinatorOutput?

    // MARK: 状态

    private(set) var pageContext: RemoteControlPageContext?
    private(set) var snapshotDTO: VehicleStatusSnapshotDTO?
    private(set) var capability: RemoteCapability = RemoteControlCapabilityFallback.capability
    private(set) var operationView: OperationViewState?
    private(set) var operationContext: RemoteOperationContext?
    private(set) var rateLimitedUntil: Date?
    private(set) var ackSlowVisible = false
    private(set) var pollingExhausted = false
    /// 本次会话被 `401203` 置为不可用的入口（服务端是最终裁判）
    private(set) var sessionDisabledOperations: Set<RemoteOperationType> = []

    private var busyKinds: Set<RemoteActionKind> = []
    private var poller: RemoteOperationPoller
    /// 当前意图（含幂等键与冻结的请求体）
    private(set) var activeIntent: RemoteControlIntentContext?
    /// 本轮恢复已查询过的 operationId（同一 operationId 本轮不重复查）
    private var resumedOperationIds: Set<String> = []
    private var snapshotVersion: String?
    private var rateLimitCancellable: PollerCancellable?
    private var retryCancellable: PollerCancellable?

    init(remoteService: RemoteControlServiceProtocol = RealRemoteControlService(),
         snapshotService: StatusSnapshotServiceProtocol = RealStatusSnapshotService(),
         store: RemoteOperationContextStoring = RemoteOperationContextStore(),
         scheduler: PollerScheduling = DispatchPollerScheduler(),
         now: @escaping () -> Date = Date.init,
         makeIdempotencyKey: @escaping () -> String = IdempotencyKeyFactory.make) {
        self.remoteService = remoteService
        self.snapshotService = snapshotService
        self.store = store
        self.scheduler = scheduler
        self.now = now
        self.makeIdempotencyKey = makeIdempotencyKey
        self.poller = RemoteOperationPoller(scheduler: scheduler, now: now)
        configurePoller()
    }

    deinit {
        poller.stop(.cancelled)
        rateLimitCancellable?.cancel()
        retryCancellable?.cancel()
    }

    private func configurePoller() {
        poller.onStop = { [weak self] reason in
            guard let self else { return }
            if reason == .exhausted {
                self.pollingExhausted = true
                self.output?.coordinatorDidExhaustPolling(true)
                // 停在「结果未知」，不落终态、不展示「执行超时」
                self.renderCurrentOperation(ackSlow: self.ackSlowVisible)
            }
        }
        poller.onAckSlow = { [weak self] in
            guard let self else { return }
            self.ackSlowVisible = true
            self.output?.coordinatorDidNoticeAckSlow()
            self.renderCurrentOperation(ackSlow: true)
        }
    }

    // MARK: - 上下文

    /// 绑定页面上下文；代次变化即停止轮询并清空快照/操作区
    func bind(context: RemoteControlPageContext) {
        guard pageContext != context else { return }
        poller.invalidateForContextChange()
        rateLimitCancellable?.cancel()
        retryCancellable?.cancel()
        pageContext = context
        snapshotDTO = nil
        snapshotVersion = nil
        operationView = nil
        operationContext = nil
        activeIntent = nil
        busyKinds.removeAll()
        rateLimitedUntil = nil
        ackSlowVisible = false
        pollingExhausted = false
        sessionDisabledOperations = []
        resumedOperationIds = []
        capability = RemoteControlCapabilityFallback.capability
        output?.coordinatorDidUpdateOperation(nil)
        output?.coordinatorDidUpdateSnapshot(SnapshotFieldPresenter.make(snapshot: nil,
                                                                         capability: capability,
                                                                         now: now()))
        RestorePendingContext()
    }

    private func RestorePendingContext() {
        guard let owner = pageContext?.accountOwner else { return }
        _ = store.purge(now: now(), accountOwner: owner)
    }

    // MARK: - 快照

    /// 读取一次快照（唯一事实源）
    func loadSnapshot() {
        guard let vin = pageContext?.normalizedVin else {
            output?.coordinatorDidUpdateSnapshot(SnapshotFieldPresenter.make(snapshot: nil,
                                                                             capability: capability,
                                                                             now: now()))
            return
        }
        snapshotService.getSnapshot(vin: vin) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(envelope):
                guard envelope.isBusinessSuccess, let dto = envelope.envelope.data else {
                    let error = RemoteControlErrorClassifier.classify(envelopeCode: envelope.envelope.code,
                                                                      retryAfter: envelope.retryAfter)
                    self.output?.coordinatorDidFail(error)
                    self.output?.coordinatorDidFailSnapshot(error.messageKey)
                    return
                }
                self.applySnapshot(dto)
            case let .failure(error):
                let classified = RemoteControlErrorClassifier.classify(transportError: error)
                self.output?.coordinatorDidFail(classified)
                // 读取失败：保留旧快照并标注「车况待刷新」
                self.output?.coordinatorDidFailSnapshot(classified.messageKey)
            }
        }
    }

    private func applySnapshot(_ dto: VehicleStatusSnapshotDTO) {
        let shouldReplaceRender = SnapshotFieldPresenter.shouldReplace(previous: snapshotVersion,
                                                                      next: dto.snapshotVersion)
        snapshotDTO = dto
        snapshotVersion = dto.snapshotVersion
        capability = RemoteCapabilityGate.resolve(snapshot: dto)
        if shouldReplaceRender {
            output?.coordinatorDidUpdateSnapshot(SnapshotFieldPresenter.make(snapshot: dto,
                                                                            capability: capability,
                                                                            now: now()))
        }
    }

    /// 手动刷新：`POST status/refresh`（202 + operationId）→ 随后无论成败读取一次 `GET status`
    func refreshSnapshot(requestedFields: [String]? = nil) {
        guard let context = pageContext, let vin = context.normalizedVin else { return }
        guard !busyKinds.contains(.refresh) else { return }
        let type = RemoteOperationType.stateRefresh
        guard isOperationEnabled(type) else {
            output?.coordinatorDidFail(.capabilityUnsupported)
            return
        }
        // 刷新是独立意图：独立幂等键（与车控不共用键）
        let intent = RemoteControlIntentContext(key: makeIdempotencyKey(), createdAt: now())
        activeIntent = intent
        setBusy(.refresh, true)
        snapshotService.refreshSnapshot(vin: vin,
                                        requestedFields: requestedFields,
                                        idempotencyKey: intent.idempotencyKey) { [weak self] result in
            guard let self else { return }
            self.setBusy(.refresh, false)
            switch result {
            case let .success(envelope):
                guard envelope.isBusinessSuccess, let accepted = envelope.envelope.data else {
                    let error = RemoteControlErrorClassifier.classify(
                        envelopeCode: envelope.envelope.code,
                        retryAfter: envelope.retryAfter,
                        inFlightOperationId: RemoteErrorDetailProbe.inFlightOperationId(from: envelope.rawData))
                    self.output?.coordinatorDidFail(error)
                    return
                }
                // 202 + operationId **不更新** snapshot；必须随后读取一次 GET status
                self.recordAccepted(accepted, context: context, intent: intent)
                self.loadSnapshot()
            case let .failure(error):
                let classified = RemoteControlErrorClassifier.classify(transportError: error)
                self.output?.coordinatorDidFail(classified)
                // 无论成败都读一次快照（保留旧值 + 标注待刷新）
                self.loadSnapshot()
                _ = classified
            }
        }
    }

    // MARK: - 提交（§5.1）

    /// 前置校验顺序：① 登录态 ② VIN 合法 ③ 上下文一致 ④ 非 busy ⑤ 能力门禁 ⑥ 请求校验
    /// - Returns: 是否真的发出了请求（false = 本地拦截 / 复用进行中操作）
    @discardableResult
    func submit(kind: RemoteActionKind,
                operationType: RemoteOperationType,
                targets: [TargetVo]? = nil,
                requestedFields: [String]? = nil,
                parameters: RemoteOperationParametersDTO? = nil) -> Bool {

        guard let context = pageContext, context.hasAccountAndVehicle else { return false }
        guard let vin = context.normalizedVin else {
            output?.coordinatorDidFail(.invalidRequest)
            return false
        }
        guard !busyKinds.contains(kind) else { return false }
        guard isOperationEnabled(operationType) else {
            output?.coordinatorDidFail(.capabilityUnsupported)
            return false
        }

        // 同 VIN 串行：已有未终态下发类操作 → 二次点击零请求
        if operationType.isDispatchOperation, let pending = inFlightDispatchContext(vin: vin) {
            let state = RemoteOperationState.parse(pending.lastKnownState)
            output?.coordinatorDidFail(.inFlight(inFlightOperationId: pending.operationId))
            if let operationId = pending.operationId, !state.isTerminal {
                beginPolling(operationId: operationId, operationType: typeOrRefresh(pending.operationType))
            }
            return false
        }

        let request = RemoteOperationSubmitRequest(vin: vin,
                                                  operationType: operationType.rawValue,
                                                  targets: targets,
                                                  requestedFields: requestedFields,
                                                  parameters: parameters)
        let violations = RemoteRequestValidator.validate(request)
        if let first = violations.first {
            // 本地拦截、不发请求；违规归 .requestConflict
            output?.coordinatorDidFail(first.error)
            return false
        }

        let intent = RemoteControlIntentContext(key: makeIdempotencyKey(), createdAt: now())
        activeIntent = intent
        _ = intent.freeze(request)
        setBusy(kind, true)
        send(request: request, intent: intent, kind: kind, context: context)
        return true
    }

    /// 同一意图内重试（`401206` / `701003` 退避 / `VEHICLE_CONTROLLER_SLEEPING`）：
    /// **键与体都不变**
    func retryCurrentIntent() {
        guard let intent = activeIntent, let body = intent.frozenBody,
              let context = pageContext else { return }
        send(request: body, intent: intent, kind: nil, context: context)
    }

    private func send(request: RemoteOperationSubmitRequest,
                      intent: RemoteControlIntentContext,
                      kind: RemoteActionKind?,
                      context: RemoteControlPageContext) {

        remoteService.submitOperation(vin: request.vin,
                                      request: request,
                                      idempotencyKey: intent.idempotencyKey) { [weak self] result in
            guard let self else { return }
            if let kind { self.setBusy(kind, false) }
            switch result {
            case let .success(envelope):
                if envelope.isBusinessSuccess, let accepted = envelope.envelope.data {
                    self.recordAccepted(accepted, context: context, intent: intent)
                    let type = RemoteOperationType(rawValue: request.operationType.uppercased()) ?? .stateRefresh
                    self.beginPolling(operationId: accepted.operationId, operationType: type)
                } else {
                    let error = RemoteControlErrorClassifier.classify(
                        envelopeCode: envelope.envelope.code,
                        retryAfter: envelope.retryAfter,
                        inFlightOperationId: RemoteErrorDetailProbe.inFlightOperationId(from: envelope.rawData))
                    self.handle(error, intent: intent)
                }
            case let .failure(error):
                let classified = RemoteControlErrorClassifier.classify(transportError: error)
                // 响应丢失：保留上下文（无 operationId），进入 unknownResult，不换键、不新建意图
                let pending = RemoteOperationContext(operationId: nil,
                                                    idempotencyKey: intent.idempotencyKey,
                                                    operationType: request.operationType,
                                                    targetKeys: (request.targets ?? []).map(\.targetKey),
                                                    vin: request.vin,
                                                    accountOwner: context.accountOwner,
                                                    submittedAt: intent.createdAt,
                                                    expiresAt: nil,
                                                    lastKnownState: RemoteOperationState.unknown(raw: "RESULT_PENDING").rawValue,
                                                    lastUpdatedAt: self.now())
                self.operationContext = pending
                self.store.upsert(pending)
                self.output?.coordinatorDidFail(classified)
                self.renderPendingUnknown()
            }
        }
    }

    // MARK: - 受理

    private func recordAccepted(_ accepted: RemoteOperationAcceptedDTO,
                                context: RemoteControlPageContext,
                                intent: RemoteControlIntentContext) {
        let expiresAt = accepted.expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
        let operationType = accepted.operationType
            ?? intent.frozenBody?.operationType
            ?? RemoteOperationType.stateRefresh.rawValue
        let targetKeys = (intent.frozenBody?.targets ?? []).map(\.targetKey)
        let parsedState = RemoteOperationState.parse(accepted.state ?? RemoteOperationState.created.rawValue)

        let pending = RemoteOperationContext(operationId: accepted.operationId,
                                            idempotencyKey: intent.idempotencyKey,
                                            operationType: operationType,
                                            targetKeys: targetKeys,
                                            vin: accepted.vin ?? context.normalizedVin,
                                            accountOwner: context.accountOwner,
                                            submittedAt: intent.createdAt,
                                            expiresAt: expiresAt,
                                            lastKnownState: parsedState.rawValue,
                                            lastUpdatedAt: now())
        operationContext = pending
        // 幂等回放：只更新状态，不新建上下文（服务端未新建、未下发）
        store.upsert(pending)
        renderPending(operationId: accepted.operationId,
                      operationType: operationType,
                      state: parsedState,
                      ackSlow: ackSlowVisible)
    }

    private func renderPending(operationId: String,
                               operationType: String,
                               state: RemoteOperationState,
                               ackSlow: Bool) {
        let view = RemoteOperationPresenter.make(operationId: operationId,
                                                operationTypeRaw: operationType,
                                                state: state,
                                                ackSlow: ackSlow,
                                                now: now())
        operationView = view
        output?.coordinatorDidUpdateOperation(view)
    }

    private func renderPendingUnknown() {
        guard let context = operationContext else { return }
        renderPending(operationId: context.operationId ?? "-",
                      operationType: context.operationType,
                      state: .unknown(raw: "RESULT_PENDING"),
                      ackSlow: false)
    }

    private func renderCurrentOperation(ackSlow: Bool) {
        guard let context = operationContext else { return }
        let state = RemoteOperationState.parse(context.lastKnownState)
        let view = RemoteOperationPresenter.make(operationId: context.operationId ?? "-",
                                                operationTypeRaw: context.operationType,
                                                state: state,
                                                ackSlow: ackSlow,
                                                now: now())
        operationView = view
        output?.coordinatorDidUpdateOperation(view)
    }

    // MARK: - 查询与轮询（§5.2）

    private func beginPolling(operationId: String, operationType: RemoteOperationType) {
        pollingExhausted = false
        ackSlowVisible = false
        output?.coordinatorDidExhaustPolling(false)
        poller.start(operationType: operationType) { [weak self] _ in
            guard let self else { return .stop(.cancelled) }
            self.queryOnce(operationId: operationId)
            return .keepPolling
        }
    }

    private func queryOnce(operationId: String) {
        remoteService.queryOperation(operationId: operationId) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success(envelope):
                guard envelope.isBusinessSuccess, let dto = envelope.envelope.data else {
                    let error = RemoteControlErrorClassifier.classify(envelopeCode: envelope.envelope.code,
                                                                      retryAfter: envelope.retryAfter,
                                                                      inFlightOperationId: RemoteErrorDetailProbe.inFlightOperationId(from: envelope.rawData))
                    if error.isAuthenticationFailure {
                        self.poller.stop(.authentication)
                    }
                    if case .operationNotFound = error {
                        // 防枚举：统一文案，清除本地该 operationId 上下文
                        self.store.remove(operationId: operationId)
                    }
                    self.output?.coordinatorDidFail(error)
                    return
                }
                self.applyQueriedOperation(dto)
            case let .failure(error):
                let classified = RemoteControlErrorClassifier.classify(transportError: error)
                if classified.isAuthenticationFailure {
                    self.poller.stop(.authentication)
                }
                self.output?.coordinatorDidFail(classified)
            }
        }
    }

    /// 查询结果落到操作区；命中终态即停止轮询并清理上下文
    func applyQueriedOperation(_ dto: RemoteOperationDTO) {
        let state = dto.parsedState
        if dto.wake?.isSessionRestored == true || dto.timeline?.acknowledgedAt != nil {
            poller.markAcknowledged()
        }

        var context = operationContext ?? RemoteOperationContext(operationId: dto.operationId,
                                                                 idempotencyKey: activeIntent?.idempotencyKey,
                                                                 operationType: dto.operationType ?? "",
                                                                 targetKeys: (dto.result?.targets ?? []).compactMap(\.targetKey),
                                                                 vin: dto.vin,
                                                                 accountOwner: pageContext?.accountOwner,
                                                                 submittedAt: now(),
                                                                 expiresAt: dto.expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) },
                                                                 lastKnownState: state.rawValue,
                                                                 lastUpdatedAt: nil)
        context.operationId = dto.operationId
        context.operationType = dto.operationType ?? context.operationType
        context.expiresAt = dto.expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
        context.lastKnownState = state.rawValue
        context.lastUpdatedAt = dto.lastUpdatedAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
        operationContext = context
        store.upsert(context)

        let ackSlow = ackSlowVisible
        let view = RemoteOperationPresenter.make(operation: dto, ackSlow: ackSlow, now: now())
        operationView = view
        output?.coordinatorDidUpdateOperation(view)

        guard state.isTerminal else { return }
        poller.stop(.terminal)
        // 终态即删上下文
        store.remove(operationId: context.storageKey)
        if state == .succeeded || state == .partial {
            output?.coordinatorDidShowToast(RemoteOperationPresenter.headlineKey(for: state))
        }
        // 结果与车况解耦：终态后**只读取一次**快照（§5.3 / §4.5 / TC-014-14）。
        // 三个触发条件（SUCCEEDED|PARTIAL、`vehicleStateConfirmed == false`、能力需刷新）
        // 必须收敛到同一次 `GET status`，否则 `vehicleStateConfirmed == false` 的
        // SUCCEEDED 会读两次（与「只追加提示并触发一次快照读取」冲突）。
        var needsSnapshotRead = state == .succeeded || state == .partial
        if view.needsSnapshotRefresh {
            needsSnapshotRead = true
        }
        if let reasonCode = dto.result?.reasonCode {
            let error = RemoteControlErrorClassifier.classify(reasonCode: reasonCode, scope: .result)
            if error.requiresCapabilityRefresh {
                needsSnapshotRead = true
            }
        }
        if needsSnapshotRead {
            loadSnapshot()
        }
    }

    /// 手动刷新当前操作（只发 `GET /operations`，零 `POST`）
    func refreshCurrentOperation() {
        guard let context = operationContext, let operationId = context.operationId else { return }
        resumedOperationIds.insert(operationId)
        queryOnce(operationId: operationId)
    }

    // MARK: - 恢复（§5.2）

    /// 冷启动 / 回前台 / 进入车辆页各调用一次：
    /// 对每条未终态上下文**先按 operationId 查原操作**；无号才用原键重放；两者皆无零请求。
    func resumeOnAppActive() {
        guard let context = pageContext, let owner = context.accountOwner else { return }
        resumedOperationIds = []
        _ = store.purge(now: now(), accountOwner: owner)
        let pendings = store.loadAll().filter { record in
            guard let currentVin = context.normalizedVin else { return record.vin == nil }
            return record.vin == nil || record.vin == currentVin
        }
        for record in pendings {
            let decision = RemoteOperationRecoveryPolicy.decide(context: record, now: now(), accountOwner: owner)
            switch decision {
            case let .query(operationId):
                guard !resumedOperationIds.contains(operationId) else { continue }
                resumedOperationIds.insert(operationId)
                operationContext = record
                queryOnce(operationId: operationId)
            case let .replay(idempotencyKey):
                replay(record: record, key: idempotencyKey)
            case .stop:
                // 零请求；保留手动刷新入口
                store.remove(operationId: record.storageKey)
            }
        }
    }

    /// 无 `operationId`：用同键同体重放；无冻结体会从上下文重建（新进程场景）
    private func replay(record: RemoteOperationContext, key: String) {
        guard let vin = record.vin ?? pageContext?.normalizedVin else { return }
        let type = RemoteOperationType(rawValue: record.operationType.uppercased()) ?? .stateRefresh
        let targets: [TargetVo]? = record.targetKeys.isEmpty ? nil : record.targetKeys.map {
            TargetVo(targetKey: $0, action: type.windowAction, positionPercent: type == .windowOpen ? 100 : nil)
        }
        let reconstructed = RemoteOperationSubmitRequest(vin: vin,
                                                        operationType: record.operationType,
                                                        targets: targets,
                                                        requestedFields: nil,
                                                        parameters: nil)
        let intent = activeIntent ?? RemoteControlIntentContext(key: key, createdAt: record.submittedAt)
        let body = intent.freeze(reconstructed)
        activeIntent = intent
        guard let context = pageContext else { return }
        send(request: body, intent: intent, kind: nil, context: context)
    }

    // MARK: - 错误处理（§9）

    private func handle(_ error: RemoteControlError, intent: RemoteControlIntentContext?) {
        output?.coordinatorDidFail(error)

        switch error.followUp {
        case .presentMessage, .presentWithBindingEntry:
            break
        case let .presentWithOperationLookup(operationId):
            // 401205：转查在飞操作；不排队、不合并、不重发
            beginPolling(operationId: operationId, operationType: .stateRefresh)
        case .presentAndDisableEntry:
            if let type = intent?.frozenBody?.operationType,
               let operationType = RemoteOperationType(rawValue: type.uppercased()) {
                sessionDisabledOperations.insert(operationType)
            }
        case .retryWithSameKey:
            if case .rateLimited = error {
                applyRateLimit(error)
            } else {
                scheduleSameKeyRetry(after: error.retryBackoff?.first ?? 2)
            }
        case .terminateIntent:
            // 401110 等：终止本次意图，**不换键、不发新请求**
            if case .rateLimited = error { break }
            activeIntent = nil
        case .handOffToSessionExpiry:
            break
        }
    }

    private func applyRateLimit(_ error: RemoteControlError) {
        guard case let .rateLimited(retryAfter) = error else { return }
        let until = now().addingTimeInterval(retryAfter)
        rateLimitedUntil = until
        output?.coordinatorDidChangeRateLimit(until)
        // 退避到期用**同键**重试；不清上下文、不消耗幂等键
        rateLimitCancellable?.cancel()
        rateLimitCancellable = scheduler.schedule(after: retryAfter) { [weak self] in
            guard let self else { return }
            self.rateLimitedUntil = nil
            self.output?.coordinatorDidChangeRateLimit(nil)
            self.retryCurrentIntent()
        }
    }

    private func scheduleSameKeyRetry(after delay: TimeInterval) {
        retryCancellable?.cancel()
        retryCancellable = scheduler.schedule(after: delay) { [weak self] in
            self?.retryCurrentIntent()
        }
    }

    // MARK: - 能力门禁（§5.5）

    func isOperationEnabled(_ type: RemoteOperationType) -> Bool {
        if sessionDisabledOperations.contains(type) { return false }
        return RemoteCapabilityGate.isOperationEnabled(type, in: capability)
    }

    func shouldRenderField(_ code: String) -> Bool {
        RemoteCapabilityGate.shouldRenderField(code, in: capability) == .visible
    }

    // MARK: - 生命周期

    func handleScenePhase(isActive: Bool) {
        guard !isActive else { return }
        poller.pauseForBackground()
    }

    func cancel() {
        poller.cancel()
        busyKinds.removeAll()
        output?.coordinatorDidChangeBusy(.lock, isBusy: false)
        output?.coordinatorDidChangeBusy(.window, isBusy: false)
        output?.coordinatorDidChangeBusy(.find, isBusy: false)
        output?.coordinatorDidChangeBusy(.climate, isBusy: false)
        output?.coordinatorDidChangeBusy(.refresh, isBusy: false)
    }

    // MARK: - 私有工具

    private func setBusy(_ kind: RemoteActionKind, _ busy: Bool) {
        if busy {
            busyKinds.insert(kind)
        } else {
            busyKinds.remove(kind)
        }
        output?.coordinatorDidChangeBusy(kind, isBusy: busy)
    }

    func isBusy(_ kind: RemoteActionKind) -> Bool { busyKinds.contains(kind) }

    private func typeOrRefresh(_ raw: String) -> RemoteOperationType {
        RemoteOperationType(rawValue: raw.uppercased()) ?? .stateRefresh
    }

    /// 同 VIN 在途下发类操作（本地串行判定）
    private func inFlightDispatchContext(vin: String) -> RemoteOperationContext? {
        let records = store.loadAll().filter { record in
            guard let recordVin = record.vin else { return false }
            guard recordVin == vin else { return false }
            guard let type = RemoteOperationType(rawValue: record.operationType.uppercased()) else { return true }
            return type.isDispatchOperation && !record.isTerminal
        }
        return records.min { $0.submittedAt < $1.submittedAt }
    }
}
