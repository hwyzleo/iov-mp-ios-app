//
//  VehicleIndexPage.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import SwiftUI

/// 购车首页
struct MarketingIndexPage: View {
    @StateObject var container: MviContainer<MarketingIndexIntentProtocol, MarketingIndexModelStateProtocol>
    private var intent: MarketingIndexIntentProtocol { container.intent }
    private var state: MarketingIndexModelStateProtocol { container.model }
    
    var body: some View {
        ZStack {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .scaleEffect(2)
            case .content:
                Content(container: container)
            case let .error(text):
                ErrorTip(text: text)
            }
        }
        .onAppear {
            intent.viewOnAppear()
        }
    }
}

extension MarketingIndexPage {
    struct Content: View {
        @StateObject var container: MviContainer<MarketingIndexIntentProtocol, MarketingIndexModelStateProtocol>

        var body: some View {
            // 购车首页只做「购车」：恒渲染车型展示 + 立即订购。
            // 有已交付/已完成车辆时，中间 Tab 由 VehicleManager.hasVehicle() 自动切到爱车页，
            // 不再在本页展示订单/车辆状态卡片。
            MarketingIndexPage.NoOrder(container: container)
        }
    }
}

struct MarketingIndexPage_Previews: PreviewProvider {
    static var previews: some View {
        MarketingIndexPage.build()
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
