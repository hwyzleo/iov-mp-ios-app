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
    /// 购车订单只读汇总；未登录 / 失败保持 0，不伪造
    @State private var vehicleOrderCount = 0

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.my_order)

            ScrollView {
                VStack(spacing: AppTheme.layout.sectionSpacing) {
                    orderGroupCard
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear {
            loadMallOrderCount()
            loadVehicleOrderCount()
        }
    }

    // MARK: - 订单分组卡片

    private var orderGroupCard: some View {
        VStack(spacing: 0) {
            MyOrderView.OrderRow(title: L10n.my_order_vehicle, count: vehicleOrderCount) {
                intent.onTapVehicleOrder()
            }
            divider
            MyOrderView.OrderRow(title: L10n.my_order_mall, count: mallOrderCount) {
                AppRouter.shared.push(.mall(.orders))
            }
            divider
            MyOrderView.OrderRow(title: L10n.my_order_service, count: 0)
        }
        .appCardStyle()
    }

    private var divider: some View {
        Rectangle()
            .fill(AppTheme.colors.borderSubtle)
            .frame(height: AppTheme.layout.borderWidth)
    }

    // MARK: - 数据加载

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

    /// 购车订单只读汇总（IOS-APP-DSN-CR-038）：真实订单数，未登录 / 失败保持 0
    private func loadVehicleOrderCount() {
        guard appGlobalState.isLogin else {
            vehicleOrderCount = 0
            return
        }
        AppDependencies.shared.marketingService.getValidVehicleSaleOrderList { result in
            if case let .success(res) = result, res.isSuccess, let list = res.data {
                vehicleOrderCount = list.count
            }
        }
    }
}

// MARK: - 组件

extension MyOrderView {

    struct OrderRow: View {
        let title: LocalizedStringKey
        var count: Int = 0
        var action: (() -> Void)?

        var body: some View {
            Button(action: { action?() }) {
                HStack(spacing: 12) {
                    Text(title)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textPrimary)
                    Spacer()
                    Text("\(count)")
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    if action != nil {
                        AppIcon(systemName: "chevron.right")
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
