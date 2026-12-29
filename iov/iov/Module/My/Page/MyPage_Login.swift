//
//  MyView_LoginContent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension MyPage {
    struct Login: View {
        var user: UserProfileSnapshot
        var tapScanAction: (() -> Void)?
        var tapQrCodeAction: (() -> Void)?
        var tapMessageAction: (() -> Void)?
        var tapSettingAction: (() -> Void)?
        var tapUserAction: (() -> Void)?
        /// 统计项「关注」→ 我的关注（CR-034）
        var tapFollowingAction: (() -> Void)?
        /// 统计项「粉丝」→ 我的粉丝（CR-034）
        var tapFollowersAction: (() -> Void)?
        /// 统计项「发布」→ 我发布的帖子
        var tapPostsAction: (() -> Void)?
        var tapOrderAction: (() -> Void)?
        var tapChargingPileAction: (() -> Void)?
        var tapPointsAction: (() -> Void)?
        var tapRightsAction: (() -> Void)?
        var tapTestDriveReportAction: (() -> Void)?
        /// 宫格「我的预约」→ 我的预约列表（CR-043）
        var tapTestDriveAppointmentsAction: (() -> Void)?
        /// 服务支持「意见反馈」→ 反馈表单（IOS-APP-DSN-CR-046）
        var tapFeedbackAction: (() -> Void)?
        
        private let gridItems = [
            GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())
        ]
        
        var body: some View {
            VStack(spacing: 0) {
                Spacer().frame(height: kStatusBarHeight)
                MyPage.TopBar(
                    tapScanAction: { tapScanAction?() },
                    tapQrCodeAction: { tapQrCodeAction?() },
                    tapMessageAction: { tapMessageAction?() },
                    tapSettingAction: { tapSettingAction?() }
                )
                .padding(.horizontal, AppTheme.layout.margin)
                
                ScrollView {
                    VStack(spacing: AppTheme.layout.spacing) {
                        
                        // 第2块：用户信息与社交统计
                        VStack(spacing: 24) {
                            HStack(spacing: 20) {
                                Button(action: { tapUserAction?() }) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(user.nickname)
                                            .font(AppTheme.fonts.bigTitle)
                                            .foregroundColor(AppTheme.colors.textPrimary)
                                        HStack(spacing: 4) {
                                            Text(LocalizedStringKey("edit_profile"))
                                            Text(">")
                                        }
                                        .font(AppTheme.fonts.subtext)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                
                                Spacer()
                                Button(action: { tapUserAction?() }) {
                                    AvatarImage(avatar: user.avatar, width: 70)
                                }
                                .buttonStyle(.plain)
                            }
                            
                            HStack(spacing: 0) {
                                StatItem(count: user.followingCount, labelKey: "following", action: tapFollowingAction)
                                StatItem(count: user.followerCount, labelKey: "followers", action: tapFollowersAction)
                                StatItem(count: user.postCount, labelKey: "posts", action: tapPostsAction)
                                StatItem(count: user.collectionCount, labelKey: "favorites")
                            }
                        }
                        .appCardStyle()
                        
                        // 第3块：消息提醒
                        // 卡片样式与点击区必须落在 Button label 内，整卡（含内边距）可点
                        Button(action: { tapMessageAction?() }) {
                            HStack(spacing: 12) {
                                ZStack {
                                    Image("icon_bell")
                                        .resizable()
                                        .renderingMode(.template)
                                        .foregroundColor(AppTheme.colors.brand)
                                        .frame(width: 24, height: 24)
                                    
                                    if user.unreadMsgCount > 0 {
                                        Text("\(user.unreadMsgCount)")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(AppTheme.colors.onBrand)
                                            .frame(width: 16, height: 16)
                                            .background(AppTheme.colors.brand)
                                            .clipShape(Circle())
                                            .offset(x: 10, y: -10)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(LocalizedStringKey("message_center"))
                                        .font(AppTheme.fonts.body)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                    Group {
                                        if let title = user.displayedMsgTitle {
                                            // 服务端标题是业务文本，不能按本地化 key 查表
                                            Text(title)
                                        } else {
                                            Text(LocalizedStringKey("no_new_messages"))
                                        }
                                    }
                                    .font(AppTheme.fonts.subtext)
                                    .foregroundColor(AppTheme.colors.textSecondary)
                                }
                                Spacer()
                                AppIcon(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundColor(AppTheme.colors.textTertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .appCardStyle()
                            .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                                           style: .continuous))
                        }
                        .buttonStyle(AppCardButtonStyle())
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(Text(LocalizedStringKey("message_center_open")))
                        
                        // 第4块：功能宫格
                        VStack(alignment: .leading, spacing: 16) {
                            Text(LocalizedStringKey("common_features"))
                                .font(AppTheme.fonts.title1)
                                .foregroundColor(AppTheme.colors.textPrimary)
                            
                            LazyVGrid(columns: gridItems, spacing: 24) {
                                FeatureItem(icon: "diamond", labelKey: "my_points", action: tapPointsAction)
                                FeatureItem(icon: "medal", labelKey: "my_rights", action: tapRightsAction)
                                FeatureItem(icon: "file", labelKey: "my_card_pack")
                                FeatureItem(icon: "order", labelKey: "my_order", action: tapOrderAction)
                                FeatureItem(icon: "icon_lock", labelKey: "my_finance")
                                FeatureItem(icon: "invite", labelKey: "my_card_pack")
                                FeatureItem(icon: "icon_vehicle", labelKey: "my_booking", action: tapTestDriveAppointmentsAction)
                                FeatureItem(icon: "testDriveReport", labelKey: "my_test_drive", action: tapTestDriveReportAction)
                                FeatureItem(icon: "icon_circle_check", labelKey: "my_insurance")
                                FeatureItem(icon: "article", labelKey: "my_activities")
                                FeatureItem(icon: "chargingPile", labelKey: "my_charging_pile", action: tapChargingPileAction)
                                Spacer()
                            }
                        }
                        .appCardStyle()
                        
                        // 第5块：服务支持
                        VStack(spacing: 0) {
                            // 意见反馈可点击整行（不再静态），联系客服保持既有静态行为
                            ListRowItem(icon: "icon_modify", labelKey: "feedback", action: tapFeedbackAction)
                            Divider().background(AppTheme.colors.fillSubtle).padding(.leading, 50)
                            ListRowItem(icon: "phone", labelKey: "contact_customer_service")
                        }
                        .appCardStyle()
                        
                        Spacer().frame(height: 100)
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 20)
                }
                .scrollIndicators(.hidden)
            }
            .appBackground()
        }
    }
}

// MARK: - 辅助组件

private struct StatItem: View {
    let count: Int
    let labelKey: String
    /// 仅有落地页的统计项可点击；其余保持纯展示（不伪造可点反馈）
    var action: (() -> Void)?

    var body: some View {
        if let action = action {
            Button(action: action) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(AppTheme.colors.textPrimary)
            Text(LocalizedStringKey(labelKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct FeatureItem: View {
    let icon: String
    let labelKey: String
    /// 有路由的入口才可点击；未实现的入口保持静态（不伪造“可点”反馈）
    var action: (() -> Void)?

    var body: some View {
        if let action = action {
            Button(action: action) {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 12) {
            Image(icon)
                .resizable()
                .renderingMode(.template)
                .foregroundColor(AppTheme.colors.brand)
                .frame(width: 26, height: 26)
            Text(LocalizedStringKey(labelKey))
                .font(.system(size: 12))
                .foregroundColor(AppTheme.colors.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

private struct ListRowItem: View {
    let icon: String
    let labelKey: String
    /// 有落地页的入口才可点击；nil 保持既有静态展示
    var action: (() -> Void)? = nil

    var body: some View {
        if let action = action {
            Button(action: action) {
                rowContent
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .combine)
        } else {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(spacing: 16) {
            Image(icon)
                .resizable()
                .renderingMode(.template)
                .foregroundColor(AppTheme.colors.textSecondary)
                .frame(width: 20, height: 20)
            Text(LocalizedStringKey(labelKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer()
            AppIcon(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(AppTheme.colors.textTertiary)
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
    }
}

struct MyView_Login_Previews: PreviewProvider {
    static var previews: some View {
        let profile = UserProfileSnapshot(
            nickname: "hwyz_leo",
            avatar: "https://example.com/avatar.png",
            followingCount: 128,
            followerCount: 2048,
            postCount: 56,
            collectionCount: 92,
            unreadMsgCount: 3,
            latestMsgTitle: "您的订单 [ORDER001] 已成功发货"
        )
        
        return MyPage.Login(user: profile)
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
