//
//  MyOrderView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MyOrderView: View {
    
    @StateObject var container: MviContainer<MyOrderIntentProtocol, MyOrderModelStateProtocol>
    private var intent: MyOrderIntentProtocol { container.intent }
    private var state: MyOrderModelStateProtocol { container.model }
    @EnvironmentObject var appGlobalState: AppGlobalState

    /// 商城订单只读汇总（分页第 0 页的 total）；未登录 / 失败保持 0，不伪造
    @State private var mallOrderCount = 0
    @State private var showMallOrders = false

    var body: some View {
        VStack {
            TopBackTitleBar(title: "我的订单")
            VStack {
                ContentList(title: "购车订单", content: "0")
                ContentList(title: "商品订单", content: "\(mallOrderCount)") {
                    showMallOrders = true
                }
                ContentList(title: "服务订单", content: "0")
            }
            .padding(20)
            Spacer()
        }
        .onAppear {
            appGlobalState.currentView = "MyOrder"
            loadMallOrderCount()
        }
        .background(
            NavigationLink("", destination: OrderPage.build(), isActive: $showMallOrders)
                .hidden()
        )
    }

    /// 个人中心商城订单只读接入（IOS-APP-DSN-CR-018 TC-018-11）
    private func loadMallOrderCount() {
        guard MallLoginGate.isLoggedIn else {
            mallOrderCount = 0
            return
        }
        RealMallService().orders(page: 0, size: 1) { result in
            if case let .success(page) = result {
                mallOrderCount = Int(page.total ?? 0)
            }
        }
    }
    
}

struct MyOrderView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        MyOrderView(container: MyOrderView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
