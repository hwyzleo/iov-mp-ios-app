//
//  MyArticleModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

// MARK: - View State

protocol MyArticleModelStateProtocol {
    var contentState: MyArticleTypes.Model.ContentState { get }
}

// MARK: - Intent Action

protocol MyArticleModelActionProtocol: MviModelActionProtocol {
}

// MARK: - Route

protocol MyArticleModelRouterProtocol: MviModelRouterProtocol {
}
