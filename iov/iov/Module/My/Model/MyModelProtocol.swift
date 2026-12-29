//
//  MyModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol MyModelStateProtocol {
    var contentState: MyTypes.Model.MyContentState { get }
    var nickname: String { get }
    var avatar: String { get }
}

// MARK: - Intent Action

protocol MyModelActionProtocol: MviModelActionProtocol {
    /// 显示未登录
    func displayNotLogin()
    /// 显示已登录
    func displayLogin()
    /// 显示扫描
    func displayScan()
}

// MARK: - Route

protocol MyModelRouterProtocol: MviModelRouterProtocol {
    /// 跳转至登录
    func routeToLogin()
    /// 跳转至消息
    func routeToMessage()
    /// 跳转至设置
    func routeToSetting()
    /// 跳转至我的二维码
    func routeToMyQrCode()
    /// 跳转至简介
    func routeToProfile()
    /// 跳转至我的作品
    func routeToMyArticle()
    /// 跳转至我发布的帖子
    func routeToMyFollowing()
    func routeToMyFollowers()
    func routeToMyPosts()
    /// 跳转至我的积分
    func routeToMyPoints()
    /// 跳转至我的权益
    func routeToMyRights()
    /// 跳转至我的订单
    func routeToMyOrder()
    /// 跳转至邀请好友
    func routeToMyInvite()
    /// 跳转至试驾报告
    func routeToTestDriveReport()
    /// 跳转至我的预约列表
    func routeToMyTestDriveAppointments()
    /// 跳转至充电桩
    func routeToChargingPile()
    /// 跳转至意见反馈提交表单
    func routeToFeedback()
    /// 跳转至我的反馈列表
    func routeToFeedbackList()
    /// 跳转至反馈详情
    func routeToFeedbackDetail(feedbackNo: String)
}
