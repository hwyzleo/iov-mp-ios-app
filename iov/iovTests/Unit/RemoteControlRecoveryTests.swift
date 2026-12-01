//
//  RemoteControlRecoveryTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-14 结果与车况解耦 / TC-014-15 上下文隔离 / TC-014-21 刷新语义配套
//

import XCTest
@testable import iov

final class RemoteControlRecoveryTests: XCTestCase {

    // MARK: - TC-014-14 结果与车况解耦

    func testSucceededTriggersExactlyOneStatusRead() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireAll()

        XCTAssertEqual(harness.snapshotService.snapshotCalls.count, 1,
                       "SUCCEEDED 后仅读取一次 GET status")
        XCTAssertEqual(harness.remote.submitCalls.count, 1, "终态后不得再发 POST")
    }

    func testPartialAlsoTriggersSnapshotRead() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation(
            RemoteControlFixtures.operationPayload(state: "PARTIAL")))]

        harness.coordinator.submit(kind: .window,
                                   operationType: .windowOpen,
                                   targets: [TargetVo(targetKey: "WINDOW:ALL", action: "OPEN", positionPercent: 100)])
        harness.scheduler.fireAll()

        XCTAssertEqual(harness.snapshotService.snapshotCalls.count, 1)
    }

    func testFailedDoesNotReadSnapshotAndKeepsLocalFieldsUntouched() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation(
            RemoteControlFixtures.operationPayload(state: "FAILED")))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireAll()

        XCTAssertTrue(harness.snapshotService.snapshotCalls.isEmpty,
                      "FAILED 且 vehicleStateConfirmed=true 时不读车况")
        XCTAssertNil(harness.coordinator.snapshotDTO, "本地不得派生任何 LOCK_STATE / 车窗值")
    }

    func testVehicleStateUnconfirmedOnlyAddsHintAndReadsSnapshotOnce() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        var payload = RemoteControlFixtures.operationPayload(state: "SUCCEEDED")
        var result = payload["result"] as! [String: Any]
        result["vehicleStateConfirmed"] = false
        payload["result"] = result
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation(payload))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireAll()

        XCTAssertEqual(harness.coordinator.operationView?.vehicleStateConfirmed, false)
        XCTAssertEqual(harness.snapshotService.snapshotCalls.count, 1, "只触发一次快照读取")
        XCTAssertEqual(harness.coordinator.operationView?.needsSnapshotRefresh, true)
    }

    // MARK: - TC-014-15 上下文隔离

    func testForeignOwnerContextIsPurgedWithoutQuery() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.store.upsert(RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
                                                    idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                                    operationType: "LOCK",
                                                    targetKeys: [],
                                                    vin: "LSGJA52U1NH000001",
                                                    accountOwner: RemoteAccountOwnerHasher.hash(accountId: "other-account"),
                                                    submittedAt: harness.now,
                                                    expiresAt: harness.now.addingTimeInterval(900),
                                                    lastKnownState: "EXECUTING",
                                                    lastUpdatedAt: harness.now))

        harness.coordinator.resumeOnAppActive()

        XCTAssertTrue(harness.store.records.isEmpty, "归属不符必须删除")
        XCTAssertTrue(harness.remote.queryCalls.isEmpty, "归属不符不得查询")
        XCTAssertTrue(harness.remote.submitCalls.isEmpty)
    }

    func testOtherVehicleContextsAreNotResumed() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.store.upsert(RemoteOperationContext(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
                                                    idempotencyKey: "op0123456789abcdef0123456789abcdef",
                                                    operationType: "LOCK",
                                                    targetKeys: [],
                                                    vin: "LSGJA52U1NH999999",
                                                    accountOwner: RemoteAccountOwnerHasher.hash(accountId: "account-1"),
                                                    submittedAt: harness.now,
                                                    expiresAt: harness.now.addingTimeInterval(900),
                                                    lastKnownState: "EXECUTING",
                                                    lastUpdatedAt: harness.now))
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]

        harness.coordinator.resumeOnAppActive()

        XCTAssertTrue(harness.remote.queryCalls.isEmpty, "其它车辆的上下文不得在本车页面查")
    }

    func testBindWithNewContextClearsStateAndIgnoresLateSnapshot() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]
        harness.coordinator.loadSnapshot()
        XCTAssertNotNil(harness.coordinator.snapshotDTO)

        harness.coordinator.bind(context: RemoteControlPageContext(accountId: "account-2",
                                                                   vehicleId: "vehicle-9",
                                                                   vin: "LSGJA52U1NH000009"))

        XCTAssertNil(harness.coordinator.snapshotDTO)
        XCTAssertNil(harness.coordinator.operationView)
        XCTAssertEqual(harness.coordinator.capability.isFromCloud, false, "切车后能力目录回到 FALLBACK")
    }

    func testAccountOwnerHashIsStableAndNotPlaintext() {
        let hash = RemoteAccountOwnerHasher.hash(accountId: "account-1")
        XCTAssertEqual(hash, RemoteAccountOwnerHasher.hash(accountId: "account-1"))
        XCTAssertNotEqual(hash, RemoteAccountOwnerHasher.hash(accountId: "account-2"))
        XCTAssertFalse(hash?.contains("account-1") ?? true)
        XCTAssertEqual(hash?.count, RemoteAccountOwnerHasher.truncatedLength)
    }

    // MARK: - 查询错误分支

    func testOperationNotFoundClearsContextAndShowsUnifiedCopy() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operationError("401201"))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireNext()

        XCTAssertEqual(harness.output.failures.last, .operationNotFound)
        XCTAssertEqual(harness.output.failures.last?.messageKey, "remote_op_not_found")
        XCTAssertTrue(harness.store.records.isEmpty, "401201 必须清除本地该 operationId 上下文")
    }

    func testAuthenticationFailureStopsPollingImmediately() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operationError("701304"))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireNext()

        XCTAssertFalse(harness.scheduler.pendingCount > 0, "认证类错误必须停止轮询")
        XCTAssertEqual(harness.output.failures.last, .authentication)
    }
}
