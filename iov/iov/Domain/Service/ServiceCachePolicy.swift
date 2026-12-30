//
//  ServiceCachePolicy.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

// MARK: - 命中上下文（缓存键 / 定向维度校验）

/// 服务页命中上下文：缓存键必须包含登录态 / 账号 / 受控上下文，跨身份不复用。
///
/// 客户端本期不上报 regionCode / 车主 / 绑定车辆 / 车型 / AB 分桶；
/// 服务端依据 SGW 注入身份求值，客户端请求不携带这些参数。
struct ServicePageContext: Hashable, Equatable {
    let isLoggedIn: Bool
    let userId: String?
    /// 本期固定 nil（未获显式授权不上报 regionCode）
    let regionCode: String?
    let appVersion: String
    let clientId: String

    init(isLoggedIn: Bool,
         userId: String? = nil,
         regionCode: String? = nil,
         appVersion: String = "",
         clientId: String = "") {
        self.isLoggedIn = isLoggedIn
        let trimmedUser = userId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.userId = trimmedUser?.isEmpty == false ? trimmedUser : nil
        let trimmedRegion = regionCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.regionCode = trimmedRegion?.isEmpty == false ? trimmedRegion : nil
        self.appVersion = appVersion
        self.clientId = clientId
    }

    /// 生产上下文：只从本地会话事实（Keychain 会话）读取登录态与 userId；regionCode 保持 nil。
    static func current() -> ServicePageContext {
        let session = AuthEnvironment.shared.sessionRepository.loadSession()
        let loggedIn = session?.hasCredentials == true
        let userId = loggedIn ? session?.userId : nil
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return ServicePageContext(isLoggedIn: loggedIn,
                                  userId: userId,
                                  regionCode: nil,
                                  appVersion: appVersion,
                                  clientId: AppConfig.tspClientId)
    }
}

// MARK: - 最近缓存（按命中上下文隔离）

/// 服务页最近成功配置的内存缓存（按 `ServicePageContext` 键控隔离，不跨身份复用）。
final class ServicePageCache {

    struct Entry: Equatable {
        let context: ServicePageContext
        let page: ServicePageViewState
        let etag: String?
    }

    static let shared = ServicePageCache()

    private let lock = NSLock()
    private var entries: [ServicePageContext: Entry] = [:]

    init() {}

    func entry(for context: ServicePageContext) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        return entries[context]
    }

    func store(_ page: ServicePageViewState, for context: ServicePageContext) {
        guard !page.releaseId.isEmpty else { return }
        let entry = Entry(context: context,
                          page: page,
                          etag: ServiceCachePolicy.etag(for: page))
        lock.lock()
        entries[context] = entry
        lock.unlock()
    }

    func remove(for context: ServicePageContext) {
        lock.lock()
        entries.removeValue(forKey: context)
        lock.unlock()
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }
}

// MARK: - ETag / 304 判定

enum ServiceCachePolicy {

    /// 动态数据组件类型判定：
    /// - `SERVICE_ENERGY`（MKT-CMS-DSN-CR-014：含能源组件页面为动态页，无 ETag / 忽略 If-None-Match、始终 200）；
    /// - `SERVICE_AFTER_SALES`（MKT-CMS-DSN-CR-016 / IOS-APP-DSN-CR-048：含售后组件页面同样为动态页）；
    /// - 预留：type 以 `SERVICE_DYNAMIC` / `SERVICE_LIVE` 开头或含 `DYNAMIC_DATA`。
    static func isDynamicDataComponent(type: String?) -> Bool {
        guard let raw = type?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return false
        }
        let upper = raw.uppercased()
        return upper == "SERVICE_ENERGY"
            || upper == "SERVICE_AFTER_SALES"
            || upper.hasPrefix("SERVICE_DYNAMIC")
            || upper.hasPrefix("SERVICE_LIVE")
            || upper.contains("DYNAMIC_DATA")
    }

    /// 含动态数据组件时禁用 ETag / 304（服务端不返回 ETag、客户端不依赖缓存）
    static func allowsConditionalGET(for page: ServicePageViewState) -> Bool {
        return !page.hasDynamicDataComponent && !page.components.contains { $0.isDynamicData }
    }

    /// ETag 由命中版本 `releaseId` 派生（强 ETag 形态）
    static func deriveETag(from releaseId: String) -> String? {
        let trimmed = releaseId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let escaped = trimmed.replacingOccurrences(of: "\"", with: "")
        guard !escaped.isEmpty else { return nil }
        return "\"\(escaped)\""
    }

    /// 页面派生 ETag（含动态组件返回 nil）
    static func etag(for page: ServicePageViewState) -> String? {
        guard allowsConditionalGET(for: page) else { return nil }
        return deriveETag(from: page.releaseId)
    }

    /// 本次可发送的 If-None-Match 值（动态组件 / 无缓存 / 空版本均返回 nil）
    static func conditionalTag(for cached: ServicePageCache.Entry?) -> String? {
        guard let cached, allowsConditionalGET(for: cached.page) else { return nil }
        return cached.etag ?? deriveETag(from: cached.page.releaseId)
    }

    /// 304 仅允许复用同一上下文、同版本且不含动态组件的缓存；
    /// 若响应携带 ETag，必须与缓存版本派生值一致。
    static func canReuseNotModified(cached: ServicePageCache.Entry?,
                                    context: ServicePageContext,
                                    responseETag: String?) -> Bool {
        guard let cached, cached.context == context, allowsConditionalGET(for: cached.page) else {
            return false
        }
        guard let expected = deriveETag(from: cached.page.releaseId) else { return false }
        if let responseETag = responseETag?.trimmingCharacters(in: .whitespacesAndNewlines),
           !responseETag.isEmpty {
            let cachedTag = cached.etag ?? expected
            return responseETag == expected || responseETag == cachedTag
        }
        return true
    }
}
