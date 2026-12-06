//
//  MyPointsModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

final class MyPointsModel: ObservableObject, MyPointsModelStateProtocol {
    @Published private(set) var contentState: MyPointsTypes.Model.ContentState = .loading
    @Published private(set) var account: PointsAccountBean?
    let routerSubject = MyPointsRouter.Subjects()
}

// MARK: - Action Protocol

extension MyPointsModel: MyPointsModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setAccount(_ account: PointsAccountBean?) {
        self.account = account
    }

    func setContentState(_ state: MyPointsTypes.Model.ContentState) {
        contentState = state
    }
}

// MARK: - Route

extension MyPointsModel: MyPointsModelRouterProtocol {
    func closeScreen() {
        routerSubject.close.send()
    }

    func routeToLedger() {
        routerSubject.screen.send(.ledger)
    }
}
