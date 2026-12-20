//
//  ServiceModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol ServiceModelStateProtocol {
    var contentState: ServiceTypes.Model.ContentState { get }
}

// MARK: - Intent Action

protocol ServiceModelActionProtocol: MviModelActionProtocol {
    /// 显示错误
    func displayError(text: String)
}

// MARK: - Route

protocol ServiceModelRouterProtocol: MviModelRouterProtocol {}
