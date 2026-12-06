//
//  MyPointsLedgerModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

final class MyPointsLedgerModel: ObservableObject, MyPointsLedgerModelStateProtocol {
    @Published private(set) var contentState: MyPointsLedgerTypes.Model.ContentState = .loading
    @Published private(set) var items: [PointsLedgerBean] = []
    @Published private(set) var selectedDirection: PointsDirection?
    @Published private(set) var hasMore: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var bannerError: PointsError?

    let routerSubject = MyPointsLedgerRouter.Subjects()

    /// 筛选顺序与服务端枚举一致：全部 + EARN / CONSUME / EXPIRE / ADJUST_GRANT / ADJUST_DEDUCT / CONSUME_REFUND
    var filters: [MyPointsLedgerTypes.Model.FilterOption] {
        [MyPointsLedgerTypes.Model.FilterOption(direction: nil)]
            + PointsDirection.allCases.map { MyPointsLedgerTypes.Model.FilterOption(direction: $0) }
    }
}

// MARK: - Action Protocol

extension MyPointsLedgerModel: MyPointsLedgerModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setItems(_ items: [PointsLedgerBean]) {
        self.items = PointsPresenter.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [PointsLedgerBean]) {
        self.items = PointsPresenter.merge(existing: self.items, incoming: items)
    }

    func setSelectedDirection(_ direction: PointsDirection?) {
        selectedDirection = direction
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        self.hasMore = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func setBannerError(_ error: PointsError?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setContentState(_ state: MyPointsLedgerTypes.Model.ContentState) {
        contentState = state
    }
}

// MARK: - Route

extension MyPointsLedgerModel: MyPointsLedgerModelRouterProtocol {
    func closeScreen() {
        routerSubject.close.send()
    }
}
