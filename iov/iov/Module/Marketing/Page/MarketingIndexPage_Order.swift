//
//  VehicleIndexPage.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import SwiftUI
import Kingfisher

/// 购车首页 - 有订单页
extension MarketingIndexPage {
    struct Order: View {
        @StateObject var container: MviContainer<MarketingIndexIntentProtocol, MarketingIndexModelStateProtocol>
        private var intent: MarketingIndexIntentProtocol { container.intent }
        /// 订阅车辆数据变化，避免在 body 中读取非响应式单例
        @ObservedObject private var vehicleManager = VehicleManager.shared
        var currentVehicleType: VehicleType
        var orderState: OrderState
        var saleModelImages: [String]
        var totalPrice: Decimal
        var saleModelDesc: String
        
        @State private var currentIndex = 0

        /// 卡片语义：只有心愿单才是「我的心愿单 / 立即订购 / 心愿单详情」
        private var cardMode: MarketingIndexCardMode {
            return MarketingIndexCardMode.resolve(currentVehicleType)
        }
        
        var body: some View {
            VStack(spacing: AppTheme.layout.spacing) {
                Spacer().frame(height: kStatusBarHeight)
                if let vehiclePo = vehicleManager.getCurrentVehicle() {
                    HStack {
                        Text(vehiclePo.displayName)
                            .font(AppTheme.fonts.title1)
                            .foregroundColor(AppTheme.colors.textPrimary)
                        Image("icon_arrow_up_down")
                            .resizable()
                            .renderingMode(.template)
                            .foregroundColor(AppTheme.colors.brand)
                            .frame(width: 20, height: 20)
                        Spacer()
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                }
                
                ScrollView {
                    VStack(spacing: AppTheme.layout.spacing) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                // 只有心愿单才是「我的心愿单」；订单与已交付/已完成车辆按订单状态渲染
                                if cardMode.isWishlist {
                                    Text(LocalizedStringKey("my_wishlist"))
                                        .font(AppTheme.fonts.title1)
                                        .bold()
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                } else {
                                    Text(orderStateTitle)
                                        .font(AppTheme.fonts.title1)
                                        .bold()
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                }
                                Spacer()
                            }
                            
                            // 车辆轮播图 (采用探索页走马灯样式)
                            ZStack(alignment: .bottom) {
                                TabView(selection: $currentIndex) {
                                    ForEach(0..<saleModelImages.count, id: \.self) { index in
                                        ZStack {
                                            if !saleModelImages[index].isEmpty {
                                                KFImage(URL(string: saleModelImages[index])!)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(height: 200)
                                            }
                                        }
                                        .tag(index)
                                    }
                                }
                                .tabViewStyle(.page(indexDisplayMode: .never))
                                .frame(height: 200)
                                .cornerRadius(AppTheme.layout.radiusCard)
                                
                                // 自定义指示器
                                HStack(spacing: 6) {
                                    ForEach(0..<saleModelImages.count, id: \.self) { index in
                                        AppIndicatorBar(isActive: currentIndex == index)
                                            .animation(.spring(), value: currentIndex)
                                    }
                                }
                                .padding(.bottom, 12)
                            }
                            
                            HStack {
                                Text(LocalizedStringKey("selected_config"))
                                    .font(AppTheme.fonts.body)
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                Spacer()
                                Text("￥\(totalPrice.formatted())")
                                    .font(AppTheme.fonts.body)
                                    .foregroundColor(AppTheme.colors.brand)
                            }
                            
                            Text(saleModelDesc)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textSecondary)
                                .lineLimit(2)
                            
                            // 操作按钮区
                            HStack(spacing: 16) {
                                if cardMode.isWishlist {
                                    RoundedCornerButton(
                                        nameLocal: LocalizedStringKey("order_now"),
                                        color: AppTheme.colors.onBrand,
                                        bgColor: AppTheme.colors.brand
                                    ) {
                                        intent.onTapOrder()
                                    }
                                } else {
                                    orderActionButtons
                                }
                            }
                            .padding(.top, 8)

                            // 订购新车：任何状态都能回到购车页面（车型展示 + 立即订购）
                            if !cardMode.isWishlist {
                                RoundedCornerButton(
                                    nameLocal: LocalizedStringKey("buy_new_vehicle"),
                                    bgColor: AppTheme.colors.textTertiary
                                ) {
                                    intent.onTapBuyNewVehicle()
                                }
                                .padding(.top, 8)
                            }
                        }
                        .appCardStyle()
                        .onTapGesture {
                            if cardMode.isWishlist {
                                intent.onTapWishlistDetail()
                            } else {
                                intent.onTapOrderDetail(orderState: orderState)
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                }
                .scrollIndicators(.hidden)
            }
            .appBackground()
        }
        
        @ViewBuilder
        private var orderActionButtons: some View {
            switch orderState {
            case .EARNEST_MONEY_UNPAID:
                RoundedCornerButton(nameLocal: LocalizedStringKey("cancel_order"), bgColor: AppTheme.colors.textTertiary) {
                    intent.onTapCancelOrder()
                }
                RoundedCornerButton(nameLocal: LocalizedStringKey("pay_earnest_money"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.brand) {
                    intent.onTapPayOrder(orderPaymentPhase: 1, paymentAmount: 5000, paymentChannel: "ALIPAY")
                }
            case .EARNEST_MONEY_PAID:
                RoundedCornerButton(nameLocal: LocalizedStringKey("request_refund"), bgColor: AppTheme.colors.textTertiary) {
                    intent.onTapCancelOrder()
                }
                RoundedCornerButton(nameLocal: LocalizedStringKey("earnest_money_to_down_payment"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.brand) {
                    intent.onTapOrderDetail(orderState: orderState)
                }
            case .DOWN_PAYMENT_UNPAID:
                RoundedCornerButton(nameLocal: LocalizedStringKey("cancel_order"), bgColor: AppTheme.colors.textTertiary) {
                    intent.onTapCancelOrder()
                }
                RoundedCornerButton(nameLocal: LocalizedStringKey("pay_down_payment"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.brand) {
                    intent.onTapPayOrder(orderPaymentPhase: 2, paymentAmount: 5000, paymentChannel: "ALIPAY")
                }
            case .DOWN_PAYMENT_PAID:
                RoundedCornerButton(nameLocal: LocalizedStringKey("lock_order"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.brand) {
                    intent.onTapLockOrder()
                }
            case .FINAL_PAYMENT_PAID:
                RoundedCornerButton(nameLocal: LocalizedStringKey("final_payment_paid"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.textTertiary) {
                    // 已支付尾款，等待提车
                }
            case .INVOICED:
                RoundedCornerButton(nameLocal: LocalizedStringKey("invoiced"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.textTertiary) {
                    // 已开票
                }
            case .DELIVERED:
                RoundedCornerButton(nameLocal: LocalizedStringKey("delivered"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.textTertiary) {
                    // 已提车
                }
            case .EXPIRED:
                // OTD-VSO-DSN-CR-005：失效订单可重新发起支付（复用原订单，云端限制最多 2 次）
                RoundedCornerButton(nameLocal: LocalizedStringKey("reopen_payment"), color: AppTheme.colors.onBrand, bgColor: AppTheme.colors.brand) {
                    intent.onTapReopenPayment()
                }
            case .CANCEL, .CLOSED:
                // 终态：不展示任何支付动作
                EmptyView()
            default:
                // 未知/中间态不提供支付动作，避免出现必然失败的按钮
                EmptyView()
            }
        }
        
        private var orderStateTitle: LocalizedStringKey {
            switch orderState {
            case .EARNEST_MONEY_UNPAID: return "earnest_money_to_be_paid"
            case .EARNEST_MONEY_PAID: return "earnest_money_paid"
            case .DOWN_PAYMENT_UNPAID: return "down_payment_to_be_paid"
            case .DOWN_PAYMENT_PAID: return "down_payment_paid"
            case .ARRANGE_PRODUCTION: return "arrange_production"
            case .ALLOCATION_VEHICLE, .SHIPPING_APPLY: return "allocation_vehicle"
            case .PREPARE_TRANSPORT, .TRANSPORTING: return "prepare_transport"
            case .PREPARE_DELIVER: return "prepare_deliver"
            case .FINAL_PAYMENT_PAID: return "final_payment_paid"
            case .INVOICED: return "invoiced"
            case .DELIVERED: return "delivered"
            case .EXPIRED: return "order_expired"
            case .CANCEL: return "order_cancelled"
            case .CLOSED: return "order_closed"
            default: return "my_order"
            }
        }
    }
}

struct MarketingIndexPage_Order_Previews: PreviewProvider {
    static var previews: some View {
        MarketingIndexPage.Order(
            container: MarketingIndexPage.buildContainer(),
            currentVehicleType: .WISHLIST,
            orderState: .WISHLIST,
            saleModelImages: [
                "https://pic.imgdb.cn/item/67065b68d29ded1a8c999b62.png",
                "https://pic.imgdb.cn/item/670685e4d29ded1a8cb9c55f.png"
            ],
            totalPrice: 188888,
            saleModelDesc: "寒01七座版 | 有备胎 | 翡翠绿车漆 | 21寸轮毂(四季胎)高亮黑 | 乌木黑内饰 | 高阶智驾"
        )
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
