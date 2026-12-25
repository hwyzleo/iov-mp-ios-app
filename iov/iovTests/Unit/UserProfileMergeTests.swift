//
//  UserProfileMergeTests.swift
//  iovTests
//
//  Created by hwyz_leo on 2026/12/3.
//

import Combine
import RealmSwift
import XCTest
@testable import iov

/// 缺陷回归：登录成功后回到“我的”页，昵称/头像不显示，切 Tab 再回来才显示
///
/// 根因：
/// 1. CIAM 登录响应（`LoginResultResponse`）只含凭证，不含昵称/头像；
/// 2. 旧实现用 `response.nickname ?? ""` 无条件覆盖本地资料，登录瞬间把资料清空；
/// 3. 资料由登录后的 `/api/mobile/account/v1/profile` 异步回填，但 Realm 对象不发布变化，
///    “我的”页不重绘，直到下次 `onAppear`（切 Tab）才读到新值。
///
/// 本用例覆盖修复后的合并规则与资料变更发布。
final class UserProfileMergeTests: XCTestCase {

    private var cancellables = Set<AnyCancellable>()

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - 构造

    /// 凭证型登录响应：与 CIAM `LoginResultResponse` 字段一致，不含任何资料字段
    private func makeCredentialOnlyLoginResponse() -> LoginResponse {
        let payload: [String: Any] = [
            "userId": "user-1",
            "newUser": false,
            "sessionId": "session-9",
            "accessToken": "access-token-9",
            "accessTokenTtl": 3600,
            "refreshToken": "refresh-token-9"
        ]
        let data = try! JSONSerialization.data(withJSONObject: payload)
        return try! JSONDecoder().decode(LoginResponse.self, from: data)
    }

    /// 本地已缓存的完整资料（未托管对象，可直接读写）
    private func makeCachedUser() -> UserManager {
        let user = UserManager()
        user.userId = "user-1"
        user.sessionId = "session-1"
        user.nickname = "老王"
        user.avatar = "https://example.com/old.png"
        user.followingCount = 12
        user.followerCount = 34
        user.postCount = 5
        user.collectionCount = 6
        user.unreadMsgCount = 2
        user.latestMsgTitle = "旧消息"
        return user
    }

    // MARK: - 合并规则

    func testCredentialOnlyLoginResponseKeepsCachedProfile() {
        let user = makeCachedUser()

        UserManager.mergeProfile(response: makeCredentialOnlyLoginResponse(), into: user)

        XCTAssertEqual(user.nickname, "老王", "登录响应不含昵称时不得清空本地昵称")
        XCTAssertEqual(user.avatar, "https://example.com/old.png", "登录响应不含头像时不得清空本地头像")
        XCTAssertEqual(user.followingCount, 12)
        XCTAssertEqual(user.followerCount, 34)
        XCTAssertEqual(user.postCount, 5)
        XCTAssertEqual(user.collectionCount, 6)
        XCTAssertEqual(user.unreadMsgCount, 2)
        XCTAssertEqual(user.latestMsgTitle, "旧消息")
        // 凭证型字段仍然需要更新
        XCTAssertEqual(user.userId, "user-1")
        XCTAssertEqual(user.sessionId, "session-9")
    }

    func testResponseProfileFieldsOverrideCache() {
        let user = makeCachedUser()
        let response = makeLoginResponse([
            "nickname": "新昵称",
            "avatar": "https://example.com/new.png",
            "followingCount": 1,
            "latestMsgTitle": "新消息"
        ])

        UserManager.mergeProfile(response: response, into: user)

        XCTAssertEqual(user.nickname, "新昵称")
        XCTAssertEqual(user.avatar, "https://example.com/new.png")
        XCTAssertEqual(user.followingCount, 1)
        XCTAssertEqual(user.unreadMsgCount, 2, "消息摘要以 UMR 拉取为准，登录响应不得覆盖未读数")
        XCTAssertEqual(user.latestMsgTitle, "旧消息", "消息摘要以 UMR 拉取为准，登录响应不得覆盖最新标题")
    }

    func testEmptyProfileStringsDoNotClearCache() {
        let user = makeCachedUser()
        let response = makeLoginResponse(["nickname": "", "avatar": "", "sessionId": ""])

        UserManager.mergeProfile(response: response, into: user)

        XCTAssertEqual(user.nickname, "老王")
        XCTAssertEqual(user.avatar, "https://example.com/old.png")
        XCTAssertEqual(user.sessionId, "session-1", "空会话标识不得覆盖既有值")
    }

    func testNewUserWithoutProfileFieldsStaysEmpty() {
        let user = UserManager()

        UserManager.mergeProfile(response: makeCredentialOnlyLoginResponse(), into: user)

        XCTAssertEqual(user.nickname, "")
        XCTAssertEqual(user.avatar, "")
        XCTAssertEqual(user.userId, "user-1")
        XCTAssertEqual(user.unreadMsgCount, 0)
        XCTAssertEqual(user.latestMsgTitle, "")
    }

    func testAccountSwitchClearsPreviousMessageSummary() {
        let user = makeCachedUser()
        let response = makeLoginResponse(["userId": "user-2"])

        UserManager.mergeProfile(response: response, into: user)

        XCTAssertEqual(user.userId, "user-2")
        XCTAssertEqual(user.unreadMsgCount, 0, "切换账号后不得保留上一账号的未读数")
        XCTAssertEqual(user.latestMsgTitle, "", "切换账号后不得保留上一账号的消息标题")
    }

    // MARK: - 视图可感知（UserProfileStore）

    func testProfileStorePublishesWorkRevisionOnNotify() {
        let store = UserProfileStore.shared
        let before = store.revision
        let expectation = expectation(description: "资料变更应发布")
        store.objectWillChange
            .sink { expectation.fulfill() }
            .store(in: &cancellables)

        store.notifyChanged()

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(store.revision, before &+ 1)
    }
}
