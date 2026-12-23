//
//  MyOrderModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class MyOrderModel: ObservableObject, MyOrderModelStateProtocol {
    @Published var contentState: MyOrderTypes.Model.ContentState = .content
}

// MARK: - Action Protocol

extension MyOrderModel: MyOrderModelActionProtocol {
    
    func displayLoading() {}
    func displayError(text: String) {
        
    }
}

// MARK: - Route

extension MyOrderModel: MyOrderModelRouterProtocol {
    func routeToLogin() {
        
    }
    
    func closeScreen() {
        
    }

    func routeToVehicleOrderList() {
        AppRouter.shared.push(.my(.vehicleOrderList))
    }
    
}

extension MyOrderTypes.Model {
    enum ContentState {
        case loading
        case content
        case error(text: String)
    }
}
