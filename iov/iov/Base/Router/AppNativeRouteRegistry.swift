//
//  AppNativeRouteRegistry.swift
//  iov
//
//  Created by iov on 2026/12/30.
//

import Foundation

/// APP 原生路由目标：统一承载 routeCode 与已校验/归一化的参数。
struct AppNativeDestination: Equatable {
    let routeCode: String
    let params: [String: String]

    /// 购车首页（推荐页/探索页 NATIVE 目标）
    static var marketingIndex: AppNativeDestination {
        AppNativeDestination(routeCode: AppNativeRouteRegistry.marketingIndexRouteCode, params: [:])
    }

    /// 预约试驾创建表单
    static var testDriveAppointmentCreate: AppNativeDestination {
        AppNativeDestination(routeCode: AppNativeRouteRegistry.testDriveAppointmentCreateRouteCode, params: [:])
    }

    /// 订单详情
    static func orderDetail(orderNo: String) -> AppNativeDestination {
        AppNativeDestination(routeCode: AppNativeRouteRegistry.orderDetailRouteCode,
                             params: ["orderNo": orderNo])
    }

    /// 解析后的原生目标映射为统一 AppRoute；参数不合法或路由不支持时返回 nil。
    var appRoute: AppRoute? {
        switch routeCode.lowercased() {
        case AppNativeRouteRegistry.marketingIndexRouteCode.lowercased():
            return .marketing(.index)
        case AppNativeRouteRegistry.orderDetailRouteCode.lowercased():
            guard let orderNo = nativeParamValue(named: "orderNo", in: params) else { return nil }
            return .marketing(.orderDetail(orderNo: orderNo))
        case AppNativeRouteRegistry.testDriveAppointmentCreateRouteCode.lowercased():
            return .my(.testDriveAppointmentCreate)
        case AppNativeRouteRegistry.testDriveAppointmentRouteCode.lowercased():
            guard let appointmentNo = nativeParamValue(named: "appointmentNo", in: params) else { return nil }
            return .my(.testDriveAppointmentDetail(appointmentNo: appointmentNo))
        case AppNativeRouteRegistry.communityPostRouteCode.lowercased():
            guard let postId = nativeParamValue(named: "postId", in: params) else { return nil }
            return .community(.communityPost(postId: postId))
        case AppNativeRouteRegistry.communityGroupRouteCode.lowercased():
            guard let groupId = nativeParamValue(named: "groupId", in: params) else { return nil }
            return .community(.communityGroup(groupId: groupId))
        case AppNativeRouteRegistry.communityActivityRouteCode.lowercased():
            guard let activityId = nativeParamValue(named: "activityId", in: params) else { return nil }
            return .community(.activity(activityId: activityId))
        case AppNativeRouteRegistry.communityArticleRouteCode.lowercased():
            guard let articleId = nativeParamValue(named: "articleId", in: params),
                  let revisionId = nativeParamValue(named: "revisionId", in: params) else { return nil }
            return .community(.article(articleId: articleId, revisionId: revisionId))
        case AppNativeRouteRegistry.communityUserRouteCode.lowercased():
            guard let userId = nativeParamValue(named: "userId", in: params) else { return nil }
            return .community(.userProfile(userId: userId))
        case AppNativeRouteRegistry.mallProductRouteCode.lowercased():
            guard let productId = nativeParamValue(named: "productId", in: params) else { return nil }
            return .mall(.product(productId: productId))
        case AppNativeRouteRegistry.mallTopicRouteCode.lowercased():
            guard let topicId = nativeParamValue(named: "topicId", in: params) else { return nil }
            return .mall(.topic(topicId: topicId))
        case AppNativeRouteRegistry.myMessageRouteCode.lowercased():
            return .my(.message)
        case AppNativeRouteRegistry.myPointsRouteCode.lowercased():
            return .my(.myPoints)
        case AppNativeRouteRegistry.afterSalesStoreRouteCode.lowercased():
            guard let code = nativeParamValue(named: "dealershipCode", in: params) else { return nil }
            return .service(.afterSalesStore(dealershipCode: code))
        case AppNativeRouteRegistry.afterSalesStoreListRouteCode.lowercased():
            let highlight = nativeParamValue(named: "dealershipCode", in: params)
            return .service(.afterSalesStoreList(highlightDealershipCode: highlight))
        case AppNativeRouteRegistry.afterSalesBookingRouteCode.lowercased():
            guard let code = nativeParamValue(named: "dealershipCode", in: params) else { return nil }
            return .service(.afterSalesBooking(dealershipCode: code))
        default:
            return nil
        }
    }
}

enum AppNativeRouteError: Error, Equatable {
    case unsupportedRoute
    case invalidParameters
}

struct AppNativeRouteRegistration {
    let routeCode: String
    let allowedParamKeys: Set<String>
    let makeDestination: ([String: String]) -> AppNativeDestination?

    init(routeCode: String,
         allowedParamKeys: Set<String>,
         makeDestination: @escaping ([String: String]) -> AppNativeDestination?) {
        self.routeCode = routeCode
        self.allowedParamKeys = Set(allowedParamKeys.map { $0.lowercased() })
        self.makeDestination = makeDestination
    }
}

/// APP 全局 NATIVE 路由白名单注册表（探索页、服务页等多个内容域共用）。
///
/// 纪律：只登记已实现并经评审的 APP 既有原生页面；未登记 routeCode / 未允许的参数键一律拒绝。
/// 内容域只负责产出 NATIVE(routeCode, params)，最终可跳转范围以本表为唯一来源。
struct AppNativeRouteRegistry {

    static let marketingIndexRouteCode = "marketing.index"
    static let orderDetailRouteCode = "order.detail"
    static let testDriveAppointmentCreateRouteCode = "marketing.testdrive.appointment.create"
    static let testDriveAppointmentRouteCode = "marketing.testdrive.appointment"
    static let communityPostRouteCode = "community.post"
    static let communityGroupRouteCode = "community.group"
    static let communityActivityRouteCode = "community.activity"
    static let communityArticleRouteCode = "community.article"
    static let communityUserRouteCode = "community.user"
    static let mallProductRouteCode = "mall.product"
    static let mallTopicRouteCode = "mall.topic"
    static let myMessageRouteCode = "my.message"
    static let myPointsRouteCode = "my.points"
    static let afterSalesStoreRouteCode = "service.aftersales.store"
    static let afterSalesStoreListRouteCode = "service.aftersales.storeList"
    static let afterSalesBookingRouteCode = "service.aftersales.booking"

    /// 生产注册表：覆盖 APP 已登记的所有既有原生路由（与 AppDeepLinkRouter 对齐，并包含服务页售后落地页）。
    static let production = AppNativeRouteRegistry(registrations: [
        AppNativeRouteRegistration(routeCode: marketingIndexRouteCode,
                                   allowedParamKeys: []) { _ in
            .marketingIndex
        },
        AppNativeRouteRegistration(routeCode: orderDetailRouteCode,
                                   allowedParamKeys: ["orderNo"]) { params in
            guard let orderNo = nativeParamValue(named: "orderNo", in: params) else { return nil }
            return .orderDetail(orderNo: orderNo)
        },
        AppNativeRouteRegistration(routeCode: testDriveAppointmentCreateRouteCode,
                                   allowedParamKeys: []) { _ in
            .testDriveAppointmentCreate
        },
        AppNativeRouteRegistration(routeCode: testDriveAppointmentRouteCode,
                                   allowedParamKeys: ["appointmentNo"]) { params in
            guard let appointmentNo = nativeParamValue(named: "appointmentNo", in: params) else { return nil }
            return AppNativeDestination(routeCode: testDriveAppointmentRouteCode,
                                        params: ["appointmentNo": appointmentNo])
        },
        AppNativeRouteRegistration(routeCode: communityPostRouteCode,
                                   allowedParamKeys: ["postId"]) { params in
            guard let postId = nativeParamValue(named: "postId", in: params) else { return nil }
            return AppNativeDestination(routeCode: communityPostRouteCode, params: ["postId": postId])
        },
        AppNativeRouteRegistration(routeCode: communityGroupRouteCode,
                                   allowedParamKeys: ["groupId"]) { params in
            guard let groupId = nativeParamValue(named: "groupId", in: params) else { return nil }
            return AppNativeDestination(routeCode: communityGroupRouteCode, params: ["groupId": groupId])
        },
        AppNativeRouteRegistration(routeCode: communityActivityRouteCode,
                                   allowedParamKeys: ["activityId"]) { params in
            guard let activityId = nativeParamValue(named: "activityId", in: params) else { return nil }
            return AppNativeDestination(routeCode: communityActivityRouteCode,
                                        params: ["activityId": activityId])
        },
        AppNativeRouteRegistration(routeCode: communityArticleRouteCode,
                                   allowedParamKeys: ["articleId", "revisionId"]) { params in
            guard let articleId = nativeParamValue(named: "articleId", in: params),
                  let revisionId = nativeParamValue(named: "revisionId", in: params) else { return nil }
            return AppNativeDestination(routeCode: communityArticleRouteCode,
                                        params: ["articleId": articleId, "revisionId": revisionId])
        },
        AppNativeRouteRegistration(routeCode: communityUserRouteCode,
                                   allowedParamKeys: ["userId"]) { params in
            guard let userId = nativeParamValue(named: "userId", in: params) else { return nil }
            return AppNativeDestination(routeCode: communityUserRouteCode, params: ["userId": userId])
        },
        AppNativeRouteRegistration(routeCode: mallProductRouteCode,
                                   allowedParamKeys: ["productId"]) { params in
            guard let productId = nativeParamValue(named: "productId", in: params) else { return nil }
            return AppNativeDestination(routeCode: mallProductRouteCode, params: ["productId": productId])
        },
        AppNativeRouteRegistration(routeCode: mallTopicRouteCode,
                                   allowedParamKeys: ["topicId"]) { params in
            guard let topicId = nativeParamValue(named: "topicId", in: params) else { return nil }
            return AppNativeDestination(routeCode: mallTopicRouteCode, params: ["topicId": topicId])
        },
        AppNativeRouteRegistration(routeCode: myMessageRouteCode,
                                   allowedParamKeys: []) { _ in
            AppNativeDestination(routeCode: myMessageRouteCode, params: [:])
        },
        AppNativeRouteRegistration(routeCode: myPointsRouteCode,
                                   allowedParamKeys: []) { _ in
            AppNativeDestination(routeCode: myPointsRouteCode, params: [:])
        },
        AppNativeRouteRegistration(routeCode: afterSalesStoreRouteCode,
                                   allowedParamKeys: ["dealershipCode"]) { params in
            guard let code = nativeParamValue(named: "dealershipCode", in: params) else { return nil }
            return AppNativeDestination(routeCode: afterSalesStoreRouteCode,
                                        params: ["dealershipCode": code])
        },
        AppNativeRouteRegistration(routeCode: afterSalesStoreListRouteCode,
                                   allowedParamKeys: ["dealershipCode"]) { params in
            let highlight = nativeParamValue(named: "dealershipCode", in: params)
            var normalized: [String: String] = [:]
            if let highlight = highlight {
                normalized["dealershipCode"] = highlight
            }
            return AppNativeDestination(routeCode: afterSalesStoreListRouteCode, params: normalized)
        },
        AppNativeRouteRegistration(routeCode: afterSalesBookingRouteCode,
                                   allowedParamKeys: ["dealershipCode"]) { params in
            guard let code = nativeParamValue(named: "dealershipCode", in: params) else { return nil }
            return AppNativeDestination(routeCode: afterSalesBookingRouteCode,
                                        params: ["dealershipCode": code])
        }
    ])

    private let registrations: [String: AppNativeRouteRegistration]

    init(registrations: [AppNativeRouteRegistration]) {
        var map: [String: AppNativeRouteRegistration] = [:]
        for registration in registrations {
            let code = registration.routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !code.isEmpty else { continue }
            map[code] = registration
        }
        self.registrations = map
    }

    var isEmpty: Bool { registrations.isEmpty }

    func resolve(routeCode: String, params: [String: String]) -> Result<AppNativeDestination, AppNativeRouteError> {
        let code = routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !code.isEmpty, let registration = registrations[code] else {
            return .failure(.unsupportedRoute)
        }
        for key in params.keys {
            guard registration.allowedParamKeys.contains(key.lowercased()) else {
                return .failure(.invalidParameters)
            }
        }
        guard let destination = registration.makeDestination(params) else {
            return .failure(.invalidParameters)
        }
        return .success(destination)
    }

    /// 对已构造的目标重新校验并映射为 AppRoute；非法目标返回 nil。
    func appRoute(for destination: AppNativeDestination) -> AppRoute? {
        guard case let .success(normalized) = resolve(routeCode: destination.routeCode,
                                                      params: destination.params) else {
            return nil
        }
        return normalized.appRoute
    }
}

/// 参数键大小写不敏感；值 trim 后非空才返回，空白归一 nil。
func nativeParamValue(named name: String, in params: [String: String]) -> String? {
    let target = name.lowercased()
    for key in params.keys.sorted() where key.lowercased() == target {
        if let value = params[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
            return value
        }
    }
    return nil
}
