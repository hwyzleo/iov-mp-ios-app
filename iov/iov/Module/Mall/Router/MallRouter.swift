//
//  MallRouter.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MallRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: MallIntentProtocol
}

// MARK: - Navigation Screens

extension MallRouter {
    enum ScreenType: RouterScreenProtocol {
        case product(productId: String)
        case topic(topicId: String)
        case cart
        case orders
        case web(url: URL)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .web:
                return .sheet
            case .product, .topic, .cart, .orders:
                return .navigationDestination
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .product(productId):
            ProductPage.build(productId: productId)
        case let .topic(topicId):
            TopicPage.build(topicId: topicId)
        case .cart:
            CartPage.build()
        case .orders:
            OrderPage.build()
        case let .web(url):
            MallWebPage(url: url)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension MallRouter {
    enum AlertScreen: RouterAlertScreenProtocol {
        case defaultAlert(title: String, message: String?)
    }

    func makeAlert(type: RouterAlertType) -> Alert {
        switch type {
        case let .defaultAlert(title, message):
            return Alert(title: Text(title),
                         message: message.map { Text($0) },
                         dismissButton: .cancel(Text("Cancel")))
        }
    }
}

// MARK: - H5（只接受 resolver 校验后的绝对 https）

struct MallWebPage: View {
    let url: URL

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall"))
            WebView(url: url)
        }
        .background(AppTheme.colors.background)
        // 自带 `TopBackTitleBar`，与商城其他页面保持一致地隐藏系统导航栏
        .navigationBarHidden(true)
    }
}
