//
//  ContentView.swift
//  iov
//
//  Created by hwyz_leo on 2024/8/31.
//

import SwiftUI

struct ContentView: View {
    
    @EnvironmentObject var globalState: AppGlobalState
    @StateObject private var appRouter = AppRouter.shared
    /// 订阅车辆数据版本号，保证车辆增删后 Tab 能自动切换（避免 body 里读非响应式单例）
    @ObservedObject private var vehicleManager = VehicleManager.shared
    /// App 版本检查全局状态（IOS-APP-DSN-CR-049）：根级强制更新页 / 可选更新 sheet
    @ObservedObject private var appVersionManager = AppVersionManager.shared
    
    init() {
        // 设置 TabBar 的外观以适配深色主题
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(AppTheme.colors.background)
        
        // 设置未选中项颜色
        appearance.stackedLayoutAppearance.normal.iconColor = UIColor(AppTheme.colors.textTertiary)
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(AppTheme.colors.textTertiary)]
        
        // 设置选中项颜色
        appearance.stackedLayoutAppearance.selected.iconColor = UIColor(AppTheme.colors.brand)
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor(AppTheme.colors.brand)]
        
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
    
    var body: some View {
        ZStack {
            navigationContent
                .sheet(item: $appRouter.presentedItem) { route in
                    destinationView(for: route)
                }
                .fullScreenCover(item: $appRouter.fullScreenItem) { route in
                    destinationView(for: route)
                }
        }
        .fullScreenCover(item: $appVersionManager.forceUpdate) { presentation in
            AppVersionForceUpdateView(presentation: presentation)
        }
        .sheet(item: $appVersionManager.optionalUpdate) { presentation in
            AppVersionOptionalUpdateView(presentation: presentation) {
                appVersionManager.dismissOptionalUpdate()
            }
        }
        .overlay(alignment: .top) {
            if let notice = appVersionManager.transientNotice {
                AppVersionTransientNoticeBanner(messageKey: notice)
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
                    .task(id: notice) {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        if appVersionManager.transientNotice == notice {
                            appVersionManager.dismissTransientNotice()
                        }
                    }
            }
        }
        .task {
            _ = appVersionManager.checkOnColdStartIfNeeded()
        }
        .preferredColorScheme(.dark)
        .background(AppTheme.colors.background.ignoresSafeArea())
        .onChange(of: appRouter.path) { _ in
            // 系统返回手势 / 导航栏返回键会直接改 path（不经 pop()），同步类型化路由栈以支持 popTo
            appRouter.syncStackToPath()
        }
    }

    private var navigationContent: some View {
        NavigationStack(path: $appRouter.path) {
            if globalState.needShowLoginPage {
                LoginPage.buildMobileLogin()
                    .onAppear {
                        globalState.parameters.removeAll()
                    }
                    .onDisappear {
                        globalState.needShowLoginPage = false
                        globalState.refreshLoginStatus()
                    }
            } else {
                TabView(selection: $globalState.selectedTab) {
                    CommunityPage.build()
                        .tabItem {
                            Image(globalState.selectedTab == 0 ? "icon_explore_active_60" : "icon_explore_60")
                                .renderingMode(.template)
                            Text(LocalizedStringKey("explore"))
                        }
                        .tag(0)
                    
                    ServicePage.build()
                        .tabItem {
                            Image(globalState.selectedTab == 1 ? "icon_service_active_60" : "icon_service_60").renderingMode(.template)
                            Text(LocalizedStringKey("service"))
                        }
                        .tag(1)
                    
                    if vehicleManager.hasVehicle() {
                        VehiclePage.build()
                            .tabItem {
                                Image(globalState.selectedTab == 2 ? "icon_hwyz_active_60" : "icon_hwyz_60").renderingMode(.template)
                                Text(LocalizedStringKey("my_vehicle"))
                            }
                            .tag(2)
                    } else {
                        MarketingIndexPage.build()
                            .tabItem {
                                Image(globalState.selectedTab == 2 ? "icon_hwyz_active_60" : "icon_hwyz_60").renderingMode(.template)
                                Text(LocalizedStringKey("buy_vehicle"))
                            }
                            .tag(2)
                    }
                    
                    MallPage.build()
                        .tabItem {
                            Image(globalState.selectedTab == 3 ? "icon_mall_active_60" : "icon_mall_60").renderingMode(.template)
                            Text(LocalizedStringKey("mall"))
                        }
                        .tag(3)
                    
                    MyPage.build()
                        .tabItem {
                            Image(globalState.selectedTab == 4 ? "icon_mine_active_60" : "icon_mine_60").renderingMode(.template)
                            Text(LocalizedStringKey("my"))
                        }
                        .tag(4)
                }
                .accentColor(AppTheme.colors.brand)
                .navigationDestination(for: AppRoute.self) { route in
                    destinationView(for: route)
                }
            }
        }
    }
    
    @ViewBuilder
    func destinationView(for route: AppRoute) -> some View {
        switch route {
        case .marketing(let marketingRoute):
            marketingDestination(for: marketingRoute)
        case .community(let communityRoute):
            communityDestination(for: communityRoute)
        case .service(let serviceRoute):
            serviceDestination(for: serviceRoute)
        case .mall(let mallRoute):
            mallDestination(for: mallRoute)
        case .my(let myRoute):
            myDestination(for: myRoute)
        case .login:
            LoginPage.buildMobileLogin()
        }
    }
    
    @ViewBuilder
    func marketingDestination(for route: MarketingRoute) -> some View {
        switch route {
        case .index:
            MarketingIndexPage.build()
                .navigationBarHidden(true)
        case .modelVariantSelection(let saleModelCode):
            // 车型代码由路由直接注入 Intent，避免在视图生命周期里写全局状态
            ModelVariantSelectionPage.build(saleModelCode: saleModelCode)
                .navigationBarHidden(true)
        case .modelConfig(let saleModelCode):
            VehicleModelConfigPage.build(saleModelCode: saleModelCode)
                .navigationBarHidden(true)
        case .orderDetail(let orderNo, let initialView):
            VehicleOrderDetailPage.build(orderNo: orderNo, initialView: initialView)
                .navigationBarHidden(true)
        case .licenseArea:
            LicenseAreaPage.build()
                .navigationBarHidden(true)
        case .dealership:
            DealershipPage.build()
                .navigationBarHidden(true)
        case .deliveryCenter:
            DeliveryCenterPage.build()
                .navigationBarHidden(true)
        case .earnestMoneyPay:
            EarnestMoneyPayPage.build()
                .navigationBarHidden(true)
        case .downPaymentPay:
            DownPaymentPayPage.build()
                .navigationBarHidden(true)
        }
    }
    
    @ViewBuilder
    func communityDestination(for route: CommunityRoute) -> some View {
        switch route {
        case let .article(articleId, revisionId):
            CommunityArticleView.build(articleId: articleId, revisionId: revisionId)
                .navigationBarHidden(true)
        case let .card(cardId, revisionId):
            CommunityCardView.build(cardId: cardId, revisionId: revisionId)
                .navigationBarHidden(true)
        case let .communityPost(postId):
            CommunityPostView.build(postId: postId)
                .navigationBarHidden(true)
        case let .communityGroup(groupId):
            CommunityGroupView.build(groupId: groupId)
                .navigationBarHidden(true)
        case let .communityTopic(topicId, name):
            CommunityTopicView.build(topicId: topicId, name: name)
                .navigationBarHidden(true)
        case let .activity(activityId):
            CommunityActivityView.build(activityId: activityId)
                .navigationBarHidden(true)
        case .search:
            CommunitySearchView.build()
                .navigationBarHidden(true)
        case .compose:
            CommunityComposeView.build(mode: .create)
                .navigationBarHidden(true)
        case let .composeEdit(postId):
            CommunityComposeView.build(mode: .edit(postId: postId))
                .navigationBarHidden(true)
        case let .composeRepost(postId):
            CommunityComposeView.build(mode: .repost(postId: postId))
                .navigationBarHidden(true)
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
                .navigationBarHidden(true)
        case let .web(url):
            ExploreManagedWebView(url: url)
                .navigationBarHidden(true)
        }
    }
    
    @ViewBuilder
    func serviceDestination(for route: ServiceRoute) -> some View {
        switch route {
        case .index:
            ServicePage.build()
        case let .web(url):
            ServiceWebPage(url: url)
                .navigationBarHidden(true)
        case let .afterSalesStore(dealershipCode):
            ServiceAfterSalesStorePage.build(dealershipCode: dealershipCode)
                .navigationBarHidden(true)
        case let .afterSalesStoreList(highlightDealershipCode):
            ServiceAfterSalesStoreListPage.build(highlightDealershipCode: highlightDealershipCode)
                .navigationBarHidden(true)
        case let .afterSalesBooking(dealershipCode):
            ServiceAfterSalesBookingPage.build(dealershipCode: dealershipCode)
                .navigationBarHidden(true)
        }
    }
    
    @ViewBuilder
    func mallDestination(for route: MallRoute) -> some View {
        switch route {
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
    
    @ViewBuilder
    func myDestination(for route: MyRoute) -> some View {
        switch route {
        case .message:
            MyMessageView.build()
                .navigationBarHidden(true)
        case .setting:
            SettingPage.build()
                .navigationBarHidden(true)
        case .myQrCode:
            MyAccountQrcodeView.build()
                .navigationBarHidden(true)
        case .profile:
            MySettingProfileView.build()
                .navigationBarHidden(true)
        case .myArticle:
            MyArticleView.build()
                .navigationBarHidden(true)
        case .myFollowing:
            MyFollowingView.build()
                .navigationBarHidden(true)
        case .myFollowers:
            MyFollowersView.build()
                .navigationBarHidden(true)
        case .myPosts:
            MyPostsView.build()
                .navigationBarHidden(true)
        case .myPoints:
            MyPointsView.build()
                .navigationBarHidden(true)
        case .myPointsLedger:
            MyPointsLedgerView.build()
                .navigationBarHidden(true)
        case .myRights:
            MyRightsView.build()
                .navigationBarHidden(true)
        case .myOrder:
            MyOrderView.build()
                .navigationBarHidden(true)
        case .vehicleOrderList:
            VehicleOrderListView.build()
                .navigationBarHidden(true)
        case .myInvite:
            MyInviteView.build()
                .navigationBarHidden(true)
        case .testDriveReport:
            TestDriveReportView.build()
                .navigationBarHidden(true)
        case .testDriveAppointment:
            TestDriveListView.build()
                .navigationBarHidden(true)
        case .testDriveAppointmentCreate:
            TestDriveFormView.build(mode: .create)
                .navigationBarHidden(true)
        case let .testDriveAppointmentDetail(appointmentNo):
            TestDriveDetailView.build(appointmentNo: appointmentNo)
                .navigationBarHidden(true)
        case let .testDriveAppointmentReschedule(appointmentNo):
            TestDriveFormView.build(mode: .reschedule(appointmentNo: appointmentNo))
                .navigationBarHidden(true)
        case .chargingPile:
            ChargingPileView.build()
                .navigationBarHidden(true)
        case .permissionManagement:
            PermissionManagementView.build()
                .navigationBarHidden(true)
        case .aboutUs:
            AboutUsView.build()
                .navigationBarHidden(true)
        case .languageSetting:
            LanguageSettingView.build()
                .navigationBarHidden(true)
        case .feedback:
            FeedbackFormView.build()
                .navigationBarHidden(true)
        case .feedbackList:
            FeedbackListView.build()
                .navigationBarHidden(true)
        case let .feedbackDetail(feedbackNo):
            FeedbackDetailView.build(feedbackNo: feedbackNo)
                .navigationBarHidden(true)
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        ContentView()
            .environmentObject(appGlobalState)
    }
}
