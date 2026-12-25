//
//  AppDeepLinkRouter.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import Foundation

/// 深链解析错误
enum AppDeepLinkError: Error, Equatable {
    /// 非 iovapp scheme
    case unsupportedScheme
    /// 未登记的 routeCode
    case unsupportedRoute
    /// 参数键越界 / 必填参数缺失或非法
    case invalidParameters
}

/// 深链路由登记项：routeCode + 允许参数 + 构造 AppRoute。
struct AppDeepLinkRegistration {
    let routeCode: String
    let allowedParamKeys: Set<String>
    let makeRoute: ([String: String]) -> AppRoute?

    init(routeCode: String,
         allowedParamKeys: Set<String>,
         makeRoute: @escaping ([String: String]) -> AppRoute?) {
        self.routeCode = routeCode
        self.allowedParamKeys = Set(allowedParamKeys.map { $0.lowercased() })
        self.makeRoute = makeRoute
    }
}

/// 深链统一入口：把 `iovapp://` URL 解析为类型化 `AppRoute`。
///
/// URL 形态：`iovapp://{routeCode}?{key}={value}&...`
/// - routeCode 统一小写点分（`{领域}.{页面}`），取自 host（也兼容 `iovapp:///routeCode` 的 path 形态）
/// - 参数取自 query，键大小写不敏感（统一 lowercased）
/// - 未登记 routeCode / 参数键越界 / 必填参数缺失一律拒绝，绝不把字符串当任意 URL 或 selector 执行
///
/// 登录门禁不在此处处理：目标页面（消息中心 / 订单等）自行在进入时触发登录门禁。
struct AppDeepLinkRouter {
    static let scheme = "iovapp"

    /// 生产注册表：只登记已实现并经评审的路由编码。
    /// 新增路由必须同时登记到本表并补充测试。
    static let production = AppDeepLinkRouter(registrations: [
        // 购车 / 营销
        AppDeepLinkRegistration(routeCode: "marketing.index", allowedParamKeys: []) { _ in
            .marketing(.index)
        },
        AppDeepLinkRegistration(routeCode: "order.detail", allowedParamKeys: ["orderno"]) { params in
            guard let orderNo = params["orderno"], !orderNo.isEmpty else { return nil }
            return .marketing(.orderDetail(orderNo: orderNo))
        },
        // 社区 / 探索
        AppDeepLinkRegistration(routeCode: "community.post", allowedParamKeys: ["postid"]) { params in
            guard let postId = params["postid"], !postId.isEmpty else { return nil }
            return .community(.communityPost(postId: postId))
        },
        AppDeepLinkRegistration(routeCode: "community.group", allowedParamKeys: ["groupid"]) { params in
            guard let groupId = params["groupid"], !groupId.isEmpty else { return nil }
            return .community(.communityGroup(groupId: groupId))
        },
        AppDeepLinkRegistration(routeCode: "community.activity", allowedParamKeys: ["activityid"]) { params in
            guard let activityId = params["activityid"], !activityId.isEmpty else { return nil }
            return .community(.activity(activityId: activityId))
        },
        AppDeepLinkRegistration(routeCode: "community.article", allowedParamKeys: ["articleid", "revisionid"]) { params in
            guard let articleId = params["articleid"], !articleId.isEmpty,
                  let revisionId = params["revisionid"], !revisionId.isEmpty else { return nil }
            return .community(.article(articleId: articleId, revisionId: revisionId))
        },
        AppDeepLinkRegistration(routeCode: "community.user", allowedParamKeys: ["userid"]) { params in
            guard let userId = params["userid"], !userId.isEmpty else { return nil }
            return .community(.userProfile(userId: userId))
        },
        // 商城
        AppDeepLinkRegistration(routeCode: "mall.product", allowedParamKeys: ["productid"]) { params in
            guard let productId = params["productid"], !productId.isEmpty else { return nil }
            return .mall(.product(productId: productId))
        },
        AppDeepLinkRegistration(routeCode: "mall.topic", allowedParamKeys: ["topicid"]) { params in
            guard let topicId = params["topicid"], !topicId.isEmpty else { return nil }
            return .mall(.topic(topicId: topicId))
        },
        // 我的
        AppDeepLinkRegistration(routeCode: "my.message", allowedParamKeys: []) { _ in
            .my(.message)
        },
        AppDeepLinkRegistration(routeCode: "my.points", allowedParamKeys: []) { _ in
            .my(.myPoints)
        },
        // 预约试驾（IOS-APP-DSN-CR-043）
        AppDeepLinkRegistration(routeCode: "marketing.testdrive.appointment", allowedParamKeys: ["appointmentno"]) { params in
            guard let appointmentNo = params["appointmentno"], !appointmentNo.isEmpty else { return nil }
            return .my(.testDriveAppointmentDetail(appointmentNo: appointmentNo))
        },
    ])

    private let registrations: [String: AppDeepLinkRegistration]

    init(registrations: [AppDeepLinkRegistration]) {
        var map: [String: AppDeepLinkRegistration] = [:]
        for registration in registrations {
            let code = registration.routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !code.isEmpty else { continue }
            map[code] = registration
        }
        self.registrations = map
    }

    /// 解析深链 URL → AppRoute。非 iovapp / 未登记 / 参数非法一律拒绝。
    func resolve(_ url: URL) -> Result<AppRoute, AppDeepLinkError> {
        guard url.scheme?.lowercased() == Self.scheme else {
            return .failure(.unsupportedScheme)
        }

        // routeCode：优先 host（iovapp://order.detail），否则 path（iovapp:///order.detail）
        let host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let rawCode = !host.isEmpty ? host : path
        let code = rawCode.lowercased()
        guard !code.isEmpty, let registration = registrations[code] else {
            return .failure(.unsupportedRoute)
        }

        // 参数：query 解析，键统一 lowercased，空值忽略
        var params: [String: String] = [:]
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items {
                guard let value = item.value, !value.isEmpty else { continue }
                params[item.name.lowercased()] = value
            }
        }
        for key in params.keys {
            guard registration.allowedParamKeys.contains(key) else {
                return .failure(.invalidParameters)
            }
        }
        guard let route = registration.makeRoute(params) else {
            return .failure(.invalidParameters)
        }
        return .success(route)
    }
}
