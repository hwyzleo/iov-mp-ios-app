//
//  UserManager.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Combine
import SwiftyJSON
import RealmSwift
import RxSwift

@objcMembers
class UserManager: Object {
    
    /// 用户标识（与认证会话关联，资料用途）
    dynamic var userId: String = ""
    /// 会话标识（与认证会话关联，资料用途）
    dynamic var sessionId: String = ""
    /// 旧版本用户令牌（仅用于一次性迁移读取，不再作为 Token 事实存储）
    dynamic var token: String = ""
    /// 旧版本刷新令牌（仅用于一次性迁移读取，不再作为 Token 事实存储）
    dynamic var refreshToken: String = ""
    /// 旧版本令牌过期时间（仅用于一次性迁移读取）
    dynamic var tokenExpiresAt: Date?
    /// 用户昵称
    dynamic var nickname: String = ""
    /// 用户头像
    dynamic var avatar: String = ""
    /// 社交统计
    dynamic var followingCount: Int = 0
    dynamic var followerCount: Int = 0
    dynamic var postCount: Int = 0
    dynamic var collectionCount: Int = 0
    /// 消息提醒
    dynamic var unreadMsgCount: Int = 0
    dynamic var latestMsgTitle: String = ""
    
    private convenience init(response: LoginResponse) {
        self.init()
        self.nickname = response.nickname ?? ""
        self.avatar = response.avatar ?? ""
        self.userId = response.userId
        self.sessionId = response.sessionId ?? ""
        self.followingCount = response.followingCount ?? 0
        self.followerCount = response.followerCount ?? 0
        self.postCount = response.postCount ?? 0
        self.collectionCount = response.collectionCount ?? 0
        self.unreadMsgCount = response.unreadMsgCount ?? 0
        self.latestMsgTitle = response.latestMsgTitle ?? ""
    }
    
    /// 获取用户信息
    class func getUser() -> UserManager? {
        let realm = RealmManager.user.realm
        realm.refresh()
        guard let user = realm.objects(UserManager.self).first,
              !user.isInvalidated else {
            return nil
        }
        return user
    }
    
    /// 是否有头像
    class func hasAvatar() -> Bool {
        return (getUser()?.avatar ?? "").isEmpty ? false : true
    }

    /// 读取资料快照（视图求值期一次性取值，避免渲染期访问 Realm 托管对象）
    class func snapshot() -> UserProfileSnapshot? {
        guard let user = getUser() else { return nil }
        return UserProfileSnapshot(
            nickname: user.nickname,
            avatar: user.avatar,
            followingCount: user.followingCount,
            followerCount: user.followerCount,
            postCount: user.postCount,
            collectionCount: user.collectionCount,
            unreadMsgCount: user.unreadMsgCount,
            latestMsgTitle: user.latestMsgTitle
        )
    }

    /// 修改昵称（内部方法）
    private class func updateNickname(nickname: String) -> Observable<UserManager> {
        let realm = RealmManager.user.realm
        do {
            var userResult: UserManager?
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    user.nickname = nickname
                    userResult = user
                }
            }
            if let result = userResult {
                UserProfileStore.shared.notifyChanged()
                return Observable.just(result)
            }
            return .error(IovError(message: "用户不存在"))
        } catch {
            return .error(error)
        }
    }
    
    /// 更新登录用户资料（仅资料，不含凭证；凭证由 AuthSessionRepository 存入 Keychain）
    ///
    /// CIAM 登录响应（`LoginResultResponse`）只含凭证与用户标识，不含昵称/头像/社交统计，
    /// 因此**响应缺省的字段不得覆盖本地已有资料**，否则登录瞬间会清空昵称与头像
    /// （缺陷：登录回到“我的”页后资料空白，切 Tab 才恢复）。
    @discardableResult
    class func updateProfile(response: LoginResponse) -> Observable<UserManager> {
        let realm = RealmManager.user.realm
        do {
            var userResult: UserManager?
            try realm.write {
                let user: UserManager
                if let existing = realm.objects(UserManager.self).first, !existing.isInvalidated {
                    user = existing
                } else {
                    let created = UserManager(response: response)
                    realm.add(created)
                    user = created
                }
                // 旧版本 Realm 中的凭证字段在迁移后必须保持为空，不做双写
                user.token = ""
                user.refreshToken = ""
                user.tokenExpiresAt = nil
                mergeProfile(response: response, into: user)
                userResult = user
            }
            if let result = userResult {
                UserProfileStore.shared.notifyChanged()
                return Observable.just(result)
            }
        } catch {
            return Observable.error(error)
        }
        return Observable.error(IovError(message: "登录失败"))
    }

    /// 合并登录响应中的资料字段到本地资料
    ///
    /// 规则：只写入响应显式提供（非空）的字段，缺省字段保留本地既有值；
    /// 这样即使登录响应不含资料，也不会把已缓存的昵称/头像/统计清零。
    static func mergeProfile(response: LoginResponse, into user: UserManager) {
        user.userId = response.userId
        if let sessionId = response.sessionId, !sessionId.isEmpty {
            user.sessionId = sessionId
        }
        if let nickname = response.nickname, !nickname.isEmpty {
            user.nickname = nickname
        }
        if let avatar = response.avatar, !avatar.isEmpty {
            user.avatar = avatar
        }
        if let followingCount = response.followingCount {
            user.followingCount = followingCount
        }
        if let followerCount = response.followerCount {
            user.followerCount = followerCount
        }
        if let postCount = response.postCount {
            user.postCount = postCount
        }
        if let collectionCount = response.collectionCount {
            user.collectionCount = collectionCount
        }
        if let unreadMsgCount = response.unreadMsgCount {
            user.unreadMsgCount = unreadMsgCount
        }
        if let latestMsgTitle = response.latestMsgTitle {
            user.latestMsgTitle = latestMsgTitle
        }
    }

    /// 用社区统计覆盖「我的」页四项统计（IOS-APP-DSN-CR-023 §5）
    ///
    /// 只在社区接口成功时调用；登录响应四字段仅作为兜底初值。
    /// 写入后发布 `UserProfileStore` 变更，让「我的」页无需切 Tab 即可重绘。
    @discardableResult
    class func applyCommunityStats(_ stats: CommunityProfileStats) -> Bool {
        let realm = RealmManager.user.realm
        var changed = false
        do {
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    user.followingCount = stats.followingCount
                    user.followerCount = stats.followerCount
                    user.postCount = stats.postCount
                    user.collectionCount = stats.collectionCount
                    changed = true
                }
            }
        } catch {
            SafeLog.log("更新社区统计失败:", error.localizedDescription)
            return false
        }
        if changed {
            UserProfileStore.shared.notifyChanged()
        }
        return changed
    }

    /// 修改昵称
    class func modifyNickname(nickname: String) -> Observable<UserManager> {
        return updateNickname(nickname: nickname)
    }

    /// 修改头像（Realm 资料缓存；权威来源为 CIAM profile.avatarUrl）
    class func modifyAvatar(avatar: String) {
        let realm = RealmManager.user.realm
        do {
            var changed = false
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    user.avatar = avatar
                    changed = true
                }
            }
            if changed {
                UserProfileStore.shared.notifyChanged()
            }
        } catch {
            SafeLog.log("更新头像缓存失败:", error.localizedDescription)
        }
    }

    /// 更新昵称和头像（登录后获取用户信息）
    class func updateNicknameAndAvatar(nickname: String, avatar: String) {
        let realm = RealmManager.user.realm
        do {
            var changed = false
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    user.nickname = nickname
                    user.avatar = avatar
                    changed = true
                }
            }
            if changed {
                UserProfileStore.shared.notifyChanged()
            }
        } catch {
            print("更新昵称头像失败: \(error)")
        }
    }

    /// 退出登录
    @discardableResult
    class func logout() -> Observable<Void> {
        return clear()
    }
    
    /// 清除用户信息
    @discardableResult
    private class func clear() -> Observable<Void> {
        let realm = RealmManager.user.realm
        do {
            try realm.write {
                realm.delete(realm.objects(UserManager.self))
                realm.refresh()
            }
            UserProfileStore.shared.notifyChanged()
            VehicleManager.shared.clear()
            return Observable.just(())
        } catch {
            return Observable.error(error)
        }
    }
    
}

// MARK: - 资料变更通知

/// 用户资料变更通知源
///
/// `UserManager` 是 Realm 托管对象，属性变化不会发布到 SwiftUI；
/// 视图（如“我的”页）只有订阅本对象的 `revision`，才能在资料异步回填后自动重绘，
/// 避免「登录回到我的页资料空白、切 Tab 才显示」这类非响应式读取问题。
/// `revision` 只表示“资料变了”，不承载任何业务状态（与 `VehicleManager.revision` 同构）。
final class UserProfileStore: ObservableObject {

    static let shared = UserProfileStore()

    @Published private(set) var revision: Int = 0

    private init() {}

    /// 通知资料已变化（写操作后调用；保证在主线程发布）
    func notifyChanged() {
        if Thread.isMainThread {
            revision &+= 1
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.revision &+= 1
            }
        }
    }
}
