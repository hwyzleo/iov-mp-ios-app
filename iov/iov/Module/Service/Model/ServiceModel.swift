//
//  ServiceModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class ServiceModel: ObservableObject, ServiceModelStateProtocol {
    @Published var contentState: ServiceTypes.Model.ContentState = .content
}

// MARK: - Action Protocol

extension ServiceModel: ServiceModelActionProtocol {
    func displayLoading() {
        contentState = .loading
    }
    func displayError(text: String) {
        contentState = .error(text: text)
    }
}

// MARK: - Route

extension ServiceModel: ServiceModelRouterProtocol {
    func closeScreen() {}
}

extension ServiceTypes.Model {
    enum ContentState {
        case loading
        case content
        case error(text: String)
    }
}
