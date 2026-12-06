//
//  MyPointsLedgerModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

// MARK: - View State

protocol MyPointsLedgerModelStateProtocol {
    var contentState: MyPointsLedgerTypes.Model.ContentState { get }
    var items: [PointsLedgerBean] { get }
    var selectedDirection: PointsDirection? { get }
    var filters: [MyPointsLedgerTypes.Model.FilterOption] { get }
    var hasMore: Bool { get }
    /// 已成功加载的页码（0 基）；加载更多时 +1
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    var bannerError: PointsError? { get }
    var routerSubject: MyPointsLedgerRouter.Subjects { get }
}

// MARK: - Intent Action

protocol MyPointsLedgerModelActionProtocol: MviModelActionProtocol {
    func setItems(_ items: [PointsLedgerBean])
    func appendItems(_ items: [PointsLedgerBean])
    func setSelectedDirection(_ direction: PointsDirection?)
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    func setBannerError(_ error: PointsError?)
    func clearBannerError()
    func setContentState(_ state: MyPointsLedgerTypes.Model.ContentState)
}

// MARK: - Route

protocol MyPointsLedgerModelRouterProtocol: MviModelRouterProtocol {
}
