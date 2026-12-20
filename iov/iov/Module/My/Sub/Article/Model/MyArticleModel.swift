//
//  MyArticleModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class MyArticleModel: ObservableObject, MyArticleModelStateProtocol {
    @Published var contentState: MyArticleTypes.Model.ContentState = .content
}

// MARK: - Action Protocol

extension MyArticleModel: MyArticleModelActionProtocol {
    func displayLoading() {}
    func displayError(text: String) {
        
    }
}

// MARK: - Route

extension MyArticleModel: MyArticleModelRouterProtocol {
    func routeToLogin() {
        
    }
    
    func closeScreen() {
        AppRouter.shared.pop()
    }
    
}

extension MyArticleTypes.Model {
    enum ContentState {
        case loading
        case content
        case error(text: String)
    }
}
