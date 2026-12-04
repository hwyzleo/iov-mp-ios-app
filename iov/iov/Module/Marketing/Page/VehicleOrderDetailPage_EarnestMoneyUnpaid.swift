//
//  VehicleOrderDetailPage_EarnestMoneyUnpaid.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/13.
//

import SwiftUI
import Kingfisher

/// 车辆订单详情 - 意向金待支付页
extension VehicleOrderDetailPage {
    struct EarnestMoneyUnpaid: View {
        @EnvironmentObject var globalState: AppGlobalState
        @StateObject var container: MviContainer<VehicleOrderDetailIntentProtocol, VehicleOrderDetailModelStateProtocol>
        private var intent: VehicleOrderDetailIntentProtocol { container.intent }
        private var state: VehicleOrderDetailModelStateProtocol { container.model }
        var saleModelImages: [String]
        var saleModelName: String
        var saleModelDesc: String
        var saleModelPrice: Decimal
        var dynamicConfigs: [(String, String, Decimal)]
        var totalPrice: Decimal
        var orderNum: String
        var orderTime: Int64
        @State private var licenseCityName = ""
        @State private var licenseCityCode = ""
        
        var body: some View {
            ZStack(alignment: .top) {
                AppTheme.colors.background.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // 顶部导航
                    TopBackTitleBar(titleLocal: L10n.order_detail, color: AppTheme.colors.textPrimary)
                        .frame(height: 54)
                    
                    ScrollView {
                        VStack(spacing: AppTheme.layout.spacing) {
                            // 1. 状态展示
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.earnest_money_to_be_paid)
                                        .font(AppTheme.fonts.bigTitle)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                }
                                Spacer()
                                AppIcon(systemName: "creditcard.fill")
                                    .font(.system(size: 40))
                                    .foregroundColor(AppTheme.colors.brand)
                            }
                            .padding(.vertical, 10)
                            
                            // 2. 车型简介卡片
                            VehicleOrderDetailPage.Intro(
                                saleModelImages: saleModelImages,
                                saleModelName: saleModelName,
                                saleModelDesc: saleModelDesc
                            )
                            .appCardStyle()
                            
                            // 3. 交付信息
                            FormSection(title: L10n.delivery_info) {
                                SelectField(label: L10n.license_city, placeholder: "请选择", value: cityName(licenseCityCode)) {
                                    intent.onTapLicenseCity()
                                }
                            }
                            
                            // 4. 价格明细
                            VStack(alignment: .leading, spacing: 12) {
                                Text(L10n.price_detail)
                                    .font(AppTheme.fonts.title1)
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                
                                VehicleOrderDetailPage.Price(
                                    saleModelPrice: saleModelPrice,
                                    dynamicConfigs: dynamicConfigs,
                                    totalPrice: totalPrice
                                )
                                .appCardStyle()
                            }
                            
                            // 5. 订单信息
                            VStack(alignment: .leading, spacing: 12) {
                                Text(L10n.order_info)
                                    .font(AppTheme.fonts.title1)
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                
                                VehicleOrderDetailPage.OrderInfo(
                                    orderNum: orderNum,
                                    orderTime: orderTime
                                )
                                .appCardStyle()
                            }
                            
                            Spacer().frame(height: 120)
                        }
                        .padding(.horizontal, AppTheme.layout.margin)
                    }
                }
                
                // 底部操作区
                VStack(spacing: 0) {
                    Spacer()
                    HStack(spacing: 16) {
                        RoundedCornerButton(
                            nameLocal: L10n.cancel_order,
                            color: AppTheme.colors.textPrimary,
                            bgColor: AppTheme.colors.fillEmphasis
                        ) {
                            intent.onTapCancelOrder()
                        }
                        
                        RoundedCornerButton(
                            nameLocal: L10n.pay_earnest_money,
                            color: AppTheme.colors.onBrand,
                            bgColor: AppTheme.colors.brand
                        ) {
                            intent.onTapPayEarnestMoney()
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 20)
                    .padding(.bottom, 34)
                    .background(AppTheme.colors.surface1.shadow(color: AppTheme.colors.onBrand.opacity(0.3), radius: 10, x: 0, y: -5))
                }
                .ignoresSafeArea()
            }
            .preferredColorScheme(.dark)
            .onAppear {
                licenseCityCode = "3101"
            }
            .onChange(of: globalState.backRefresh) { _ in
                if globalState.backRefresh {
                    globalState.backRefresh = false
                    if let code = AppGlobalState.shared.parameters["licenseCityCode"] as? String {
                        licenseCityCode = code
                    }
                }
            }
        }
        
        private func cityName(_ code: String) -> String {
            return Cities[code] ?? Provinces[code] ?? code
        }
    }
}

// MARK: - 私有辅助组件 (复用风格)

private struct FormSection<Content: View>: View {
    var title: LocalizedStringKey
    let content: Content
    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            VStack { content }
            .appCardStyle()
        }
    }
}

private struct SelectField: View {
    var label: LocalizedStringKey
    var placeholder: String
    var value: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .frame(width: 100, alignment: .leading)
                Text(value.isEmpty ? placeholder : value)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(value.isEmpty ? AppTheme.colors.textTertiary : AppTheme.colors.textPrimary)
                Spacer()
                AppIcon(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }
}

struct VehicleOrderDetailPage_EarnestMoneyUnpaid_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        VehicleOrderDetailPage.EarnestMoneyUnpaid(
            container: VehicleOrderDetailPage.buildContainer(),
            saleModelImages: [
                "https://pic.imgdb.cn/item/67065b68d29ded1a8c999b62.png",
                "https://pic.imgdb.cn/item/670685e4d29ded1a8cb9c55f.png"
            ],
            saleModelName: "寒01七座版",
            saleModelDesc: "寒01七座版 | 有备胎 | 翡翠绿车漆 | 21寸轮毂(四季胎)高亮黑 | 乌木黑内饰 | 高阶智驾",
            saleModelPrice: 188888,
            dynamicConfigs: [
                ("RZ", "全尺寸备胎", 5000),
                ("QA", "星夜黑", 0),
                ("FA", "21英寸单色轮毂", 0),
                ("NA", "墨玉黑", 0),
                ("HA", "高阶智驾", 10000)
            ],
            totalPrice: 205888,
            orderNum: "ORDERNUM001",
            orderTime: 1729403155
        )
        .environmentObject(appGlobalState)
        .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
