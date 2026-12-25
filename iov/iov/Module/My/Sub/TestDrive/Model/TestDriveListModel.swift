//
//  TestDriveListModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

final class TestDriveListModel: ObservableObject, TestDriveListModelStateProtocol {
    @Published private(set) var contentState: TestDriveTypes.Model.ContentState = .loading
    @Published private(set) var items: [CrmTestDriveAppointmentDTO] = []
    @Published private(set) var hasMore: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var bannerError: CrmFailure?
}

// MARK: - Action Protocol

extension TestDriveListModel: TestDriveListModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setContentState(_ state: TestDriveTypes.Model.ContentState) {
        contentState = state
    }

    func setItems(_ items: [CrmTestDriveAppointmentDTO]) {
        self.items = Self.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [CrmTestDriveAppointmentDTO]) {
        self.items = Self.merge(existing: self.items, incoming: items)
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        self.hasMore = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func setBannerError(_ error: CrmFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    /// 按 appointmentNo 去重，保持服务端顺序（缺失单号的条目已在服务层过滤）
    private static func merge(existing: [CrmTestDriveAppointmentDTO],
                              incoming: [CrmTestDriveAppointmentDTO]) -> [CrmTestDriveAppointmentDTO] {
        var seen = Set(existing.map(\.appointmentNo))
        var result = existing
        for item in incoming where !seen.contains(item.appointmentNo) {
            seen.insert(item.appointmentNo)
            result.append(item)
        }
        return result
    }
}

// MARK: - Route

extension TestDriveListModel: TestDriveListModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }

    func routeToCreate() {
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))
    }

    func routeToDetail(appointmentNo: String) {
        AppRouter.shared.push(.my(.testDriveAppointmentDetail(appointmentNo: appointmentNo)))
    }
}
