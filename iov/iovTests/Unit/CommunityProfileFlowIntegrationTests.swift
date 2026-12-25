//
//  CommunityProfileFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//
//  TC-023-6（IOS-APP-DSN-CR-023 §5）：全链路集成
//  「我的」页进入 → CommunityProfileLoader → RealCommunityProfileService → TspApi
//  → StubURLProtocol → UserManager（Realm 四项统计）→ UserProfileStore 刷新信号。
//

import XCTest
import RealmSwift
@testable import iov

final class CommunityProfileFlowIntegrationTests: XCTestCase {

    /// 已有用户资料的备份（用例结束后原样恢复，避免污染其他用例）
    private struct Backup {
        var userId: String
        var sessionId: String
        var nickname: String
        var avatar: String
        var followingCount: Int
        var followerCount: Int
        var postCount: Int
        var collectionCount: Int
        var unreadMsgCount: Int
        var latestMsgTitle: String
    }

    private var backup: Backup?
    private var previousLoginState: Bool = false

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        previousLoginState = AppGlobalState.shared.isLogin
        prepareUser()
    }

    override func tearDown() {
        restoreUser()
        AppGlobalState.shared.isLogin = previousLoginState
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 成功链路

    func testSuccessOverridesFourStatsEndToEnd() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(data: commProfileJSON(userId: "user-1",
                                                     postCount: 30,
                                                     followerCount: 40,
                                                     followeeCount: 50,
                                                     favoriteCount: 60)))
        }
        let scheduler = MviTestScheduler()

        let result = runLoader(makeLoader())

        XCTAssertNotNil(try? result.get())
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/comm/v1/user/user-1/profile")

        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.followingCount, 50, "关注数取 followeeCount")
        XCTAssertEqual(snapshot?.followerCount, 40, "粉丝数取 followerCount")
        XCTAssertEqual(snapshot?.postCount, 30, "发布数取 postCount")
        XCTAssertEqual(snapshot?.collectionCount, 60, "收藏数取 favoriteCount")
        // 登录四字段以外的资料不受影响
        XCTAssertEqual(snapshot?.nickname, "社区用户")

        scheduler.waitForMainPublish()
        XCTAssertGreaterThan(UserProfileStore.shared.revision, revisionBeforeStart,
                             "覆盖成功后必须发布资料变更，供「我的」页重绘")
    }

    // MARK: - 失败链路（静默降级）

    func testUnauthorizedKeepsFallbackValues() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(code: "104002", message: "未登录"), status: 401)
        }

        let result = runLoader(makeLoader())

        XCTAssertEqual(result.failureValue, .unauthorized)
        assertFallbackStatsUnchanged()
    }

    func testBusinessFailureKeepsFallbackValues() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(code: "104003", message: "用户不存在"))
        }

        let result = runLoader(makeLoader())

        XCTAssertEqual(result.failureValue, .unknown)
        assertFallbackStatsUnchanged()
    }

    func testMalformedBodyKeepsFallbackValues() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500,
                                         body: Data("<html>oops</html>".utf8),
                                         headers: ["Content-Type": "text/html"])
        }

        let result = runLoader(makeLoader())

        XCTAssertEqual(result.failureValue, .invalidResponse)
        assertFallbackStatsUnchanged()
    }

    func testSuccessWithoutDataKeepsFallbackValues() {
        StubURLProtocol.handler = { _ in .json(commEnvelope()) }

        let result = runLoader(makeLoader())

        XCTAssertEqual(result.failureValue, .invalidResponse)
        assertFallbackStatsUnchanged()
    }

    // MARK: - 「我的」页入口集成

    func testMyIntentRefreshesCommunityStatsOnAppear() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(data: commProfileJSON(postCount: 7,
                                                     followerCount: 8,
                                                     followeeCount: 9,
                                                     favoriteCount: 10)))
        }
        AppGlobalState.shared.isLogin = true
        let model = MyModel()
        let intent = MyIntent(model: model,
                              communityProfileLoader: makeLoader(),
                              messageSummaryLoader: makeIsolatedMessageSummaryLoader())

        intent.viewOnAppear()

        let expectation = expectation(description: "stats applied")
        waitForStats { user in
            user.postCount == 7 && user.followingCount == 9 && user.collectionCount == 10
        } completion: { applied in
            XCTAssertTrue(applied, "「我的」页进入后应完成社区统计覆盖")
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)

        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.followingCount, 9)
        XCTAssertEqual(snapshot?.followerCount, 8)
        XCTAssertEqual(snapshot?.postCount, 7)
        XCTAssertEqual(snapshot?.collectionCount, 10)
        // 视图层不出现错误态（失败才可能改变状态，这里成功必须保持 login）
        if case .login = model.contentState {} else {
            XCTFail("成功覆盖不应改变页面状态")
        }
    }

    func testMyIntentUnauthorizedDoesNotChangePageState() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(code: "104002", message: "未登录"), status: 401)
        }
        AppGlobalState.shared.isLogin = true
        let model = MyModel()
        let intent = MyIntent(model: model,
                              communityProfileLoader: makeLoader(),
                              messageSummaryLoader: makeIsolatedMessageSummaryLoader())

        intent.viewOnAppear()
        let expectation = expectation(description: "request finished")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.4) { expectation.fulfill() }
        wait(for: [expectation], timeout: 2)

        if case .login = model.contentState {} else {
            XCTFail("社区统计失败必须静默降级，不得把页面切成错误态")
        }
        assertFallbackStatsUnchanged()
    }

    // MARK: - 工具

    private func makeLoader() -> CommunityProfileLoader {
        return CommunityProfileLoader(service: RealCommunityProfileService(api: makeStubbedDependencies().communityAPI))
    }

    /// 隔离消息摘要刷新：本用例只验证社区统计，不访问真实网络也不覆盖摘要字段
    private func makeIsolatedMessageSummaryLoader() -> MessageSummaryLoader {
        let service = MessageStubService()
        service.unreadHandler = { .failure(.network) }
        return MessageSummaryLoader(service: service,
                                    userIdProvider: { "user-1" },
                                    log: { _ in })
    }

    private var revisionBeforeStart: Int = 0

    private func runLoader(_ loader: CommunityProfileLoader) -> Result<CommunityProfileStats, CommProfileError> {
        revisionBeforeStart = UserProfileStore.shared.revision
        let expectation = self.expectation(description: "community profile")
        var output: Result<CommunityProfileStats, CommProfileError>?
        let lock = NSLock()
        loader.refresh { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output ?? .failure(.invalidResponse)
    }

    private func assertFallbackStatsUnchanged() {
        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.followingCount, 1)
        XCTAssertEqual(snapshot?.followerCount, 2)
        XCTAssertEqual(snapshot?.postCount, 3)
        XCTAssertEqual(snapshot?.collectionCount, 4)
    }

    /// 轮询等待统计覆盖完成（Realm 写入在 Alamofire 主队列回调上完成）
    /// 注意：`RealmManager` 缓存的 `Realm` 实例是线程绑定的，只能在测试线程轮询，
    /// 不能切到后台队列读取（会抛 `Realm accessed from incorrect thread`）。
    private func waitForStats(_ predicate: @escaping (UserManager) -> Bool,
                              completion: @escaping (Bool) -> Void) {
        func current() -> Bool {
            let realm = RealmManager.user.realm
            realm.refresh()
            guard let user = realm.objects(UserManager.self).first, !user.isInvalidated else { return false }
            return predicate(user)
        }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if current() {
                completion(true)
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        completion(current())
    }

    // MARK: - Realm 夹具

    /// 准备一个「登录兜底四字段」用户：follow=1 / fans=2 / posts=3 / collection=4
    private func prepareUser() {
        let realm = RealmManager.user.realm
        do {
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    backup = Backup(userId: user.userId,
                                    sessionId: user.sessionId,
                                    nickname: user.nickname,
                                    avatar: user.avatar,
                                    followingCount: user.followingCount,
                                    followerCount: user.followerCount,
                                    postCount: user.postCount,
                                    collectionCount: user.collectionCount,
                                    unreadMsgCount: user.unreadMsgCount,
                                    latestMsgTitle: user.latestMsgTitle)
                } else {
                    let user = UserManager()
                    user.userId = "user-1"
                    user.nickname = "社区用户"
                    user.avatar = "https://example.com/a.png"
                    realm.add(user)
                }
                let user = realm.objects(UserManager.self).first
                user?.userId = "user-1"
                user?.nickname = "社区用户"
                user?.followingCount = 1
                user?.followerCount = 2
                user?.postCount = 3
                user?.collectionCount = 4
            }
        } catch {
            XCTFail("准备 Realm 用户失败: \(error)")
        }
    }

    private func restoreUser() {
        let realm = RealmManager.user.realm
        do {
            try realm.write {
                guard let user = realm.objects(UserManager.self).first, !user.isInvalidated else { return }
                if let backup = backup {
                    user.userId = backup.userId
                    user.sessionId = backup.sessionId
                    user.nickname = backup.nickname
                    user.avatar = backup.avatar
                    user.followingCount = backup.followingCount
                    user.followerCount = backup.followerCount
                    user.postCount = backup.postCount
                    user.collectionCount = backup.collectionCount
                    user.unreadMsgCount = backup.unreadMsgCount
                    user.latestMsgTitle = backup.latestMsgTitle
                } else {
                    realm.delete(realm.objects(UserManager.self))
                }
            }
        } catch {
            XCTFail("恢复 Realm 用户失败: \(error)")
        }
    }
}

// MARK: - 主线程发布等待

/// 等待 `UserProfileStore` 的主线程发布落地（`notifyChanged` 在后台线程时会异步派发）
private final class MviTestScheduler {
    func waitForMainPublish() {
        let expectation = XCTestExpectation(description: "main publish")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { expectation.fulfill() }
        XCTWaiter().wait(for: [expectation], timeout: 2)
    }
}
