//
//  MyPointsModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

// MARK: - View State

protocol MyPointsModelStateProtocol {
    var contentState: MyPointsTypes.Model.ContentState { get }
    /// 服务端账户快照；`nil` 表示账户不存在（按 0 积分展示）
    var account: PointsAccountBean? { get }
    var routerSubject: MyPointsRouter.Subjects { get }
}

// MARK: - Intent Action

protocol MyPointsModelActionProtocol: MviModelActionProtocol {
    func setAccount(_ account: PointsAccountBean?)
    func setContentState(_ state: MyPointsTypes.Model.ContentState)
}

// MARK: - Route

protocol MyPointsModelRouterProtocol: MviModelRouterProtocol {
    /// 进入「积分明细」页
    func routeToLedger()
}
