//
//  MyIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

class MyIntent: MviIntentProtocol {
    private weak var modelAction: MyModelActionProtocol?
    private weak var modelRouter: MyModelRouterProtocol?
    /// 社区统计覆盖器（IOS-APP-DSN-CR-023 §5）：已登录进页时拉取并静默覆盖四项统计
    private let communityProfileLoader: CommunityProfileLoader
    /// 消息中心摘要加载器：已登录进页时从 UMR 拉取未读数与最新消息标题
    private let messageSummaryLoader: MessageSummaryLoader
    
    init(model: MyModelActionProtocol & MyModelRouterProtocol,
         communityProfileLoader: CommunityProfileLoader = CommunityProfileLoader(),
         messageSummaryLoader: MessageSummaryLoader = .shared) {
        self.modelAction = model
        self.modelRouter = model
        self.communityProfileLoader = communityProfileLoader
        self.messageSummaryLoader = messageSummaryLoader
    }
    
    func viewOnAppear() {
        modelAction?.displayLoading()
        if AppGlobalState.shared.isLogin {
            modelAction?.displayLogin()
            refreshCommunityProfile()
            refreshMessageSummary()
        } else {
            modelAction?.displayNotLogin()
        }
    }

    /// 社区统计后台刷新：失败仅留日志，不弹错、不阻塞页面（设计 §5）
    private func refreshCommunityProfile() {
        communityProfileLoader.refresh { result in
            if case let .failure(error) = result {
                SafeLog.log("「我的」页社区统计静默降级:", String(describing: error))
            }
        }
    }

    /// 消息摘要后台刷新：失败保留上一次成功值，仅留日志，不弹错、不阻塞页面
    private func refreshMessageSummary() {
        messageSummaryLoader.refresh { result in
            if case let .failure(error) = result {
                SafeLog.log("「我的」页消息摘要静默降级:", String(describing: error))
            }
        }
    }
}

extension MyIntent: MyIntentProtocol {
    func onTapScan() {
        if AppGlobalState.shared.isLogin {
            modelAction?.displayScan()
        } else {
            modelRouter?.routeToLogin()
        }
    }
    func onTapMyQrCode() {
        if AppGlobalState.shared.isLogin {
            modelRouter?.routeToMyQrCode()
        } else {
            modelRouter?.routeToLogin()
        }
    }
    func onTapBackFromScan() {
        viewOnAppear()
    }
    func onTapLogin() {
        modelRouter?.routeToLogin()
    }
    func onTapMessage() {
        modelRouter?.routeToMessage()
    }
    func onTapSetting() {
        modelRouter?.routeToSetting()
    }
    func onTapProfile() {
        modelRouter?.routeToProfile()
    }
    func onTapMyArticle() {
        modelRouter?.routeToMyArticle()
    }
    func onTapMyFollowing() {
        modelRouter?.routeToMyFollowing()
    }
    func onTapMyFollowers() {
        modelRouter?.routeToMyFollowers()
    }
    func onTapMyPosts() {
        modelRouter?.routeToMyPosts()
    }
    func onTapMyPoints() {
        modelRouter?.routeToMyPoints()
    }
    func onTapMyRights() {
        modelRouter?.routeToMyRights()
    }
    func onTapMyOrder() {
        modelRouter?.routeToMyOrder()
    }
    func onTapMyInvite() {
        modelRouter?.routeToMyInvite()
    }
    func onTapTestDriveReport() {
        modelRouter?.routeToTestDriveReport()
    }
    func onTapMyTestDriveAppointments() {
        modelRouter?.routeToMyTestDriveAppointments()
    }
    func onTapChargingPile() {
        modelRouter?.routeToChargingPile()
    }
    func onTapFeedback() {
        modelRouter?.routeToFeedback()
    }
    func onTapFeedbackList() {
        modelRouter?.routeToFeedbackList()
    }
    func onTapFeedbackDetail(feedbackNo: String) {
        modelRouter?.routeToFeedbackDetail(feedbackNo: feedbackNo)
    }
}
