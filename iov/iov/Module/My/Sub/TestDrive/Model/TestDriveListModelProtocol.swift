//
//  TestDriveListModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

// MARK: - View State

protocol TestDriveListModelStateProtocol {
    var contentState: TestDriveTypes.Model.ContentState { get }
    var items: [CrmTestDriveAppointmentDTO] { get }
    var hasMore: Bool { get }
    /// 已成功加载的页码（0 基）；加载更多时 +1
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    var bannerError: CrmFailure? { get }
}

// MARK: - Intent Action

protocol TestDriveListModelActionProtocol: MviModelActionProtocol {
    func setContentState(_ state: TestDriveTypes.Model.ContentState)
    func setItems(_ items: [CrmTestDriveAppointmentDTO])
    func appendItems(_ items: [CrmTestDriveAppointmentDTO])
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    func setBannerError(_ error: CrmFailure?)
    func clearBannerError()
}

// MARK: - Route

protocol TestDriveListModelRouterProtocol: MviModelRouterProtocol {
    func routeToCreate()
    func routeToDetail(appointmentNo: String)
}
