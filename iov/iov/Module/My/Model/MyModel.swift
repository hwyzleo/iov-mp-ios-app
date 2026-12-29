//
//  MyModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class MyModel: ObservableObject, MyModelStateProtocol {
    @Published var contentState: MyTypes.Model.MyContentState = .notLogin
    var nickname: String = ""
    var avatar: String = ""
}

// MARK: - Action Protocol

extension MyModel: MyModelActionProtocol {
    func displayNotLogin() {
        contentState = .notLogin
    }
    
    func displayLogin() {
        contentState = .login
    }
    
    func displayScan() {
        contentState = .scan
    }
    
    func displayLoading() {
        contentState = .loading
    }
    func displayError(text: String) {
        contentState = .error(text: text)
    }
}

// MARK: - Route

extension MyModel: MyModelRouterProtocol {
    func closeScreen() {}
    func routeToLogin() {
        AppRouter.shared.push(.login)
    }
    func routeToMessage() {
        AppRouter.shared.push(.my(.message))
    }
    func routeToSetting() {
        AppRouter.shared.push(.my(.setting))
    }
    func routeToMyQrCode() {
        AppRouter.shared.push(.my(.myQrCode))
    }
    func routeToProfile() {
        AppRouter.shared.push(.my(.profile))
    }
    func routeToMyArticle() {
        AppRouter.shared.push(.my(.myArticle))
    }
    func routeToMyFollowing() {
        AppRouter.shared.push(.my(.myFollowing))
    }
    func routeToMyFollowers() {
        AppRouter.shared.push(.my(.myFollowers))
    }
    func routeToMyPosts() {
        AppRouter.shared.push(.my(.myPosts))
    }
    func routeToMyPoints() {
        AppRouter.shared.push(.my(.myPoints))
    }
    func routeToMyRights() {
        AppRouter.shared.push(.my(.myRights))
    }
    func routeToMyOrder() {
        AppRouter.shared.push(.my(.myOrder))
    }
    func routeToMyInvite() {
        AppRouter.shared.push(.my(.myInvite))
    }
    func routeToTestDriveReport() {
        AppRouter.shared.push(.my(.testDriveReport))
    }
    func routeToMyTestDriveAppointments() {
        AppRouter.shared.push(.my(.testDriveAppointment))
    }
    func routeToChargingPile() {
        AppRouter.shared.push(.my(.chargingPile))
    }
    func routeToFeedback() {
        AppRouter.shared.push(.my(.feedback))
    }
    func routeToFeedbackList() {
        AppRouter.shared.push(.my(.feedbackList))
    }
    func routeToFeedbackDetail(feedbackNo: String) {
        let no = feedbackNo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !no.isEmpty else { return }
        AppRouter.shared.push(.my(.feedbackDetail(feedbackNo: no)))
    }
}

extension MyTypes.Model {
    enum MyContentState {
        case loading
        case notLogin
        case login
        case scan
        case error(text: String)
    }
}
