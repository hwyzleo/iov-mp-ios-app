//
//  VehicleOrderListView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import SwiftUI

/// 「购车订单」列表（IOS-APP-DSN-CR-038）。
///
/// 数据只来自 VSO `getValidVehicleSaleOrderList`：只读列表 + 空态 / 首屏错误态，
/// 点击行进入既有订单详情续办；不本地伪造订单、不展示原始错误码。
struct VehicleOrderListView: View {

    @StateObject var container: MviContainer<VehicleOrderListIntentProtocol, VehicleOrderListModelStateProtocol>
    private var intent: VehicleOrderListIntentProtocol { container.intent }
    private var state: VehicleOrderListModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.my_order)

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state.contentState {
        case .loading:
            Spacer()
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .scaleEffect(1.6)
            Spacer()
        case .error:
            ExploreStatusView(icon: "exclamationmark.triangle",
                              message: L10n.vehicle_order_error,
                              actionTitle: L10n.explore_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .content:
            if state.items.isEmpty {
                ScrollView {
                    EmptyState()
                        .padding(.top, 96)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(state.items) { item in
                            VehicleOrderRow(item: item) {
                                intent.onTapOrder(item)
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - 组件

    struct VehicleOrderRow: View {
        let item: VehicleOrderListItemViewState
        let onTap: () -> Void

        var body: some View {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.displayName.isEmpty ? item.orderNo : item.displayName)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                        Text(item.orderNo)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textTertiary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(Self.stateTitle(item.orderState))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.brand)
                    AppIcon(systemName: "chevron.right")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                // 原实现额外 14pt 内边距叠加 appCardStyle 默认 16 构成双内边距；
                // 去重后合并为单一内边距，保持视觉总内边距 30 不变
                .appCardStyle(padding: AppTheme.layout.cardPadding + 14)
                .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                               style: .continuous))
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .combine)
        }

        /// 订单状态 → 标题 key（与旧购车首页订单卡片口径一致）
        private static func stateTitle(_ state: OrderState) -> LocalizedStringKey {
            switch state {
            case .WISHLIST: return "my_wishlist"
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
            case .DELIVERED, .COMPLETED: return "delivered"
            case .EXPIRED: return "order_expired"
            case .CANCEL: return "order_cancelled"
            case .CLOSED: return "order_closed"
            }
        }
    }

    struct EmptyState: View {
        var body: some View {
            VStack(spacing: 12) {
                AppIcon(systemName: "doc.text")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(L10n.vehicle_order_empty)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        }
    }
}

#if DEBUG
struct VehicleOrderListView_Previews: PreviewProvider {
    static var previews: some View {
        VehicleOrderListView.build()
    }
}
#endif
