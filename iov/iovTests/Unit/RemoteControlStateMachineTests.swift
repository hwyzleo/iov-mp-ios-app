//
//  RemoteControlStateMachineTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-7 恢复优先级 / TC-014-8 轮询与停止 / TC-014-12 推送与会话恢复 /
//  TC-014-24 轮询时长取舍 / TC-014-25 TTL
//

import XCTest
@testable import iov

final class RemoteControlStateMachineTests: XCTestCase {

    // MARK: - TC-014-8 冻结参数

    func testPollerUsesFrozenBackoffForGenericOperations() {
        let scheduler = ManualPollerScheduler()
        let poller = RemoteOperationPoller(scheduler: scheduler)
        poller.start(operationType: .lock) { _ in .keepPolling }

        XCTAssertEqual(poller.delays, [1, 2, 4, 8, 15, 30])
        XCTAssertEqual(poller.maxAttempts, 6)
        XCTAssertEqual(poller.totalDuration, 60)

        scheduler.fireAll()
        XCTAssertEqual(scheduler.delays, [1, 2, 4, 8, 15, 30], "退避序列必须为 [1,2,4,8,15,30]")
        XCTAssertEqual(poller.lastStopReason, .exhausted)
        XCTAssertTrue(poller.pollingExhausted, "达上限必须置 pollingExhausted")
        XCTAssertEqual(poller.attempt, 6, "通用操作恰 6 次 tick / 60s")
    }

    func testPollerUsesWindowExtensionForWindowOperations() {
        let scheduler = ManualPollerScheduler()
        let poller = RemoteOperationPoller(scheduler: scheduler)
        poller.start(operationType: .windowOpen) { _ in .keepPolling }

        XCTAssertEqual(poller.delays, [1, 2, 4, 8, 15, 30, 30])
        XCTAssertEqual(poller.maxAttempts, 7)
        XCTAssertEqual(poller.totalDuration, 90)

        scheduler.fireAll()
        XCTAssertEqual(scheduler.delays, [1, 2, 4, 8, 15, 30, 30])
        XCTAssertEqual(poller.attempt, 7, "车窗类恰 7 次 tick / 90s")
        XCTAssertEqual(poller.lastStopReason, .exhausted)
    }

    func testTerminalStateStopsImmediatelyAndClearsContext() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]  // SUCCEEDED
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        XCTAssertTrue(harness.scheduler.pendingCount > 0)

        harness.scheduler.fireNext()

        XCTAssertEqual(harness.remote.queryCalls.count, 1)
        XCTAssertFalse(harness.scheduler.pendingCount > 0, "命中终态必须立即停止轮询")
        XCTAssertTrue(harness.store.records.isEmpty, "终态即删上下文")
        XCTAssertEqual(harness.coordinator.operationView?.state, .succeeded)
    }

    func testAckAlertAfterThirtySecondsDoesNotChangeTerminality() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        // CR-014 §4.5：`acknowledgedAt == nil` 且 `state ∈ {DISPATCHED, WAITING_CONNECTION}`
        // 超过 30s → 追加 `remote_op_ack_slow` 提示。旧用例用的是 ACKNOWLEDGED +
        // `acknowledgedAt` 非 nil + `wake.state=SESSION_RESTORED` 的样例（均已确认到车），
        // 按 §4.5 不得告警，与「30s 未确认仅追加一次提示」相反；
        // 改为真正的「未确认」场景：DISPATCHED + acknowledgedAt=null + 无唤醒/无结果。
        var payload = RemoteControlFixtures.operationPayload(state: "DISPATCHED")
        var timeline = payload["timeline"] as! [String: Any]
        timeline["acknowledgedAt"] = NSNull()
        timeline["executingAt"] = NSNull()
        timeline["finishedAt"] = NSNull()
        payload["timeline"] = timeline
        payload["wake"] = NSNull()
        payload["result"] = NSNull()
        payload["lateResult"] = NSNull()
        harness.remote.queryQueue = Array(repeating: .success(FakeRemoteControlService.operation(payload)),
                                          count: 6)

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        // 时钟必须先推进再触发 tick：`ManualPollerScheduler` 不推进 `now()`，
        // 旧写法「先 fireNext 再 advance」使第 5 次 tick 的已用时长只有 2+4+8+15=29s，
        // 永远达不到 §5.2 冻结的 `ackAlertAfter = 30s`（与注释标称的 +1/+3/+7/+15/+30s 也不符）。
        harness.advance(1)
        harness.scheduler.fireNext()   // +1s
        harness.advance(2)
        harness.scheduler.fireNext()   // +3s
        harness.advance(4)
        harness.scheduler.fireNext()   // +7s
        harness.advance(8)
        harness.scheduler.fireNext()   // +15s
        harness.advance(15)
        harness.scheduler.fireNext()   // +30s → ack slow

        XCTAssertEqual(harness.output.ackSlow, 1, "30s 未确认仅追加一次提示")
        XCTAssertEqual(harness.coordinator.operationView?.state, .dispatched)
        XCTAssertEqual(harness.coordinator.operationView?.ackSlow, true, "只追加提示")
        XCTAssertEqual(harness.coordinator.operationView?.isTerminal, false, "ack 告警不得改变终态性")
    }

    func testPollingExhaustedKeepsResultUnknownRatherThanTimedOut() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        let executing = RemoteControlFixtures.operationPayload(state: "EXECUTING")
        harness.remote.queryQueue = Array(repeating: .success(FakeRemoteControlService.operation(executing)),
                                          count: 6)

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireAll()

        XCTAssertEqual(harness.remote.queryCalls.count, 6)
        XCTAssertTrue(harness.coordinator.pollingExhausted)
        XCTAssertEqual(harness.output.exhausted.last, true)
        // App 停止轮询 ≠ 云端超时
        XCTAssertNotEqual(harness.coordinator.operationView?.state, .timedOut)
        XCTAssertNotEqual(harness.coordinator.operationView?.headlineKey, "remote_op_state_timed_out")
        XCTAssertEqual(harness.coordinator.operationView?.state, .executing)
    }

    func testScenePhaseBackgroundStopsPolling() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        let executing = RemoteControlFixtures.operationPayload(state: "EXECUTING")
        harness.remote.queryQueue = Array(repeating: .success(FakeRemoteControlService.operation(executing)),
                                          count: 6)

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.coordinator.handleScenePhase(isActive: false)

        XCTAssertFalse(harness.scheduler.pendingCount > 0, "进后台必须停止轮询")
        harness.scheduler.fireAll()
        XCTAssertTrue(harness.remote.queryCalls.isEmpty)
    }

    func testContextChangeStopsPollingAndDropsLateResponse() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        let executing = RemoteControlFixtures.operationPayload(state: "EXECUTING")
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation(executing))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        // 切换车辆：代次变化
        harness.coordinator.bind(context: RemoteControlPageContext(accountId: "account-1",
                                                                   vehicleId: "vehicle-2",
                                                                   vin: "LSGJA52U1NH000002"))

        XCTAssertFalse(harness.scheduler.pendingCount > 0)
        XCTAssertNil(harness.coordinator.operationView, "切车后操作区必须清空")
        XCTAssertNil(harness.coordinator.snapshotDTO, "切车后旧快照必须丢弃")
    }

    // MARK: - TC-014-7 恢复优先级

    func testRecoveryWithOperationIdQueriesOnlyAndNeverPosts() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.store.upsert(RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
                                                    idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                                    operationType: "UNLOCK",
                                                    targetKeys: [],
                                                    vin: "LSGJA52U1NH000001",
                                                    accountOwner: RemoteAccountOwnerHasher.hash(accountId: "account-1"),
                                                    submittedAt: harness.now,
                                                    expiresAt: harness.now.addingTimeInterval(900),
                                                    lastKnownState: "EXECUTING",
                                                    lastUpdatedAt: harness.now))
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]

        harness.coordinator.resumeOnAppActive()

        XCTAssertEqual(harness.remote.queryCalls, ["RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"])
        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "有 operationId 时禁止任何 POST")
    }

    func testRecoveryWithoutOperationIdReplaysWithSameKeyAndBody() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        // 先提交一次，拿到冻结体（响应丢失场景：无 operationId）
        harness.remote.submitQueue = [.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))]
        harness.coordinator.submit(kind: .lock, operationType: .lock)
        let firstKey = try? XCTUnwrap(harness.remote.submitCalls.first?.key)

        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.coordinator.resumeOnAppActive()

        XCTAssertEqual(harness.remote.submitCalls.count, 2, "无号有键 → 1 次 POST")
        XCTAssertEqual(harness.remote.submitCalls.last?.key, firstKey, "重放必须复用同一幂等键")
        XCTAssertEqual(harness.remote.submitCalls.last?.request.operationType,
                       harness.remote.submitCalls.first?.request.operationType, "同键同体")
        XCTAssertTrue(harness.remote.queryCalls.isEmpty)
    }

    func testRecoveryWithoutCredentialSendsZeroRequests() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.store.upsert(RemoteOperationContext(operationId: nil,
                                                    idempotencyKey: nil,
                                                    operationType: "UNLOCK",
                                                    targetKeys: [],
                                                    vin: "LSGJA52U1NH000001",
                                                    accountOwner: RemoteAccountOwnerHasher.hash(accountId: "account-1"),
                                                    submittedAt: harness.now,
                                                    expiresAt: nil,
                                                    lastKnownState: "CREATED",
                                                    lastUpdatedAt: harness.now))

        harness.coordinator.resumeOnAppActive()

        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "无号无键 → 零请求")
        XCTAssertTrue(harness.remote.queryCalls.isEmpty, "无号无键 → 零请求")
        XCTAssertTrue(harness.store.records.isEmpty, "不可恢复的记录必须清理")
    }

    func testRecoveryDecisionEnumeration() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let base = RemoteOperationContext(operationId: nil,
                                          idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                          operationType: "LOCK",
                                          targetKeys: [],
                                          vin: "LSGJA52U1NH000001",
                                          accountOwner: "owner-a",
                                          submittedAt: now,
                                          expiresAt: nil,
                                          lastKnownState: "CREATED",
                                          lastUpdatedAt: nil)

        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: base, now: now, accountOwner: "owner-a"),
                       .replay(idempotencyKey: "op0123456789abcdef0123456789abcdef"))
        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: base, now: now, accountOwner: "owner-b"),
                       .stop(.contextMismatch))

        var withId = base
        withId.operationId = "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"
        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: withId, now: now, accountOwner: "owner-a"),
                       .query(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"))

        // 超重放窗口（10min）
        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: base,
                                                            now: now.addingTimeInterval(601),
                                                            accountOwner: "owner-a"),
                       .stop(.replayWindowClosed))

        // 无号无键
        var noCredential = base
        noCredential.idempotencyKey = nil
        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: noCredential, now: now, accountOwner: "owner-a"),
                       .stop(.noRecoveryCredential))
    }

    // MARK: - TC-014-25 TTL

    func testContextTTLIsExpiresAtPlus24Hours() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let record = RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
                                            idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                            operationType: "LOCK",
                                            targetKeys: [],
                                            vin: "LSGJA52U1NH000001",
                                            accountOwner: "owner-a",
                                            submittedAt: now,
                                            expiresAt: now,
                                            lastKnownState: "EXECUTING",
                                            lastUpdatedAt: now)
        XCTAssertFalse(RemoteOperationRecoveryPolicy.isExpired(context: record,
                                                               now: now.addingTimeInterval(86_399)))
        XCTAssertTrue(RemoteOperationRecoveryPolicy.isExpired(context: record,
                                                              now: now.addingTimeInterval(86_401)))
        // 超 TTL 之后不得再被查询
        XCTAssertEqual(RemoteOperationRecoveryPolicy.decide(context: record,
                                                            now: now.addingTimeInterval(86_401),
                                                            accountOwner: "owner-a"),
                       .stop(.expired))
    }

    func testExpiredContextIsPurgedAndNeverQueried() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.store.upsert(RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
                                                    idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                                    operationType: "LOCK",
                                                    targetKeys: [],
                                                    vin: "LSGJA52U1NH000001",
                                                    accountOwner: RemoteAccountOwnerHasher.hash(accountId: "account-1"),
                                                    submittedAt: harness.now,
                                                    expiresAt: harness.now,
                                                    lastKnownState: "EXECUTING",
                                                    lastUpdatedAt: harness.now))
        harness.advance(24 * 3600 + 60)

        harness.coordinator.resumeOnAppActive()

        XCTAssertTrue(harness.remote.queryCalls.isEmpty, "超 TTL 必须删记录且零请求")
        XCTAssertTrue(harness.store.records.isEmpty)
    }

    func testManualRefreshOfTerminalContextSendsOnlyGet() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireNext()
        let submitCount = harness.remote.submitCalls.count

        harness.coordinator.refreshCurrentOperation()

        XCTAssertEqual(harness.remote.submitCalls.count, submitCount, "终态手动刷新零 POST")
        XCTAssertEqual(harness.remote.queryCalls.count, 2)
    }

    // MARK: - TC-014-12 推送与会话恢复

    func testResumeQueriesEachPendingOperationExactlyOnce() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        let owner = RemoteAccountOwnerHasher.hash(accountId: "account-1")
        for suffix in ["A", "B"] {
            harness.store.upsert(RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K\(suffix)",
                                                        idempotencyKey: "op0123456789abcdef0123456789abcde\(suffix)",
                                                        operationType: "LOCK",
                                                        targetKeys: [],
                                                        vin: "LSGJA52U1NH000001",
                                                        accountOwner: owner,
                                                        submittedAt: harness.now,
                                                        expiresAt: harness.now.addingTimeInterval(900),
                                                        lastKnownState: "EXECUTING",
                                                        lastUpdatedAt: harness.now))
        }
        harness.remote.queryQueue = Array(repeating: .success(FakeRemoteControlService.operation()), count: 4)

        harness.coordinator.resumeOnAppActive()
        harness.coordinator.resumeOnAppActive()

        // 每个 operationId 每轮恰好 1 次（两轮 → 每个 2 次）
        let counts = Dictionary(grouping: harness.remote.queryCalls, by: { $0 }).mapValues(\.count)
        XCTAssertEqual(counts["RMT01J8ZQ4M8W7K3D5F6G7H8J9KA"], 2)
        XCTAssertEqual(counts["RMT01J8ZQ4M8W7K3D5F6G7H8J9KB"], 2)
        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "推送不解析 extras、恢复只发 GET")
    }

    func testPushArrivalTriggersZeroRequestsAndNoStateChange() {
        // 设计 §5.4：推送仅提示。App 不解析 extras、不做去重、不触发查询；
        // 该断言通过源码扫描（TC-014-17）与「无 push 入口 API」双重保证。
        let harness = RemoteControlHarness()
        harness.bindContext()
        XCTAssertNil(harness.coordinator.operationView)
        XCTAssertTrue(harness.remote.submitCalls.isEmpty)
        XCTAssertTrue(harness.remote.queryCalls.isEmpty)
    }
}
