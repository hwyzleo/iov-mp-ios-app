//
//  MallPage.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MallPage: View {

    @StateObject var container: MviContainer<MallIntentProtocol, MallModel>
    @StateObject private var login = MallLoginCoordinator()
    @State private var searchText: String = ""

    private var intent: MallIntentProtocol { container.intent }
    private var model: MallModel { container.model }
    private var state: MallModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            header

            switch state.contentState {
            case .loading:
                Spacer()
                MallLoadingView()
                Spacer()
            case .empty:
                Spacer()
                MallEmptyStateView(textKey: "mall_empty")
                Spacer()
            case let .error(failure):
                Spacer()
                MallErrorStateView(failure: failure) {
                    intent.onRefresh()
                }
                Spacer()
            case .content:
                channelTabs
                ScrollView {
                    VStack(spacing: AppTheme.layout.spacing) {
                        if let failure = state.presentationError {
                            MallErrorBanner(failure: failure) {
                                intent.onDismissError()
                            }
                        }
                        channelContent
                        Spacer().frame(height: 40)
                    }
                    .padding(.top, 12)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    intent.onRefresh()
                }
            }
        }
        .background(AppTheme.colors.background)
        .onAppear {
            searchText = state.keyword
            intent.viewOnAppear()
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
    }
}

// MARK: - 顶部（搜索 + 购物车 + 订单）

private extension MallPage {

    var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                AppIcon(systemName: "magnifyingglass")
                    .foregroundColor(AppTheme.colors.textTertiary)
                TextField(LocalizedStringKey("search_mall_placeholder"), text: $searchText)
                    .font(.system(size: 14))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .submitLabel(.search)
                    .onSubmit {
                        intent.onSubmitSearch(text: searchText)
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        intent.onClearSearch()
                    } label: {
                        AppIcon(systemName: "xmark.circle.fill")
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusBadge)

            Button {
                login.requireLogin {
                    intent.onTapCart()
                }
            } label: {
                AppIcon(systemName: "cart")
                    .font(.system(size: 18))
                    .foregroundColor(AppTheme.colors.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LocalizedStringKey("mall_cart"))

            Button {
                login.requireLogin {
                    intent.onTapOrders()
                }
            } label: {
                AppIcon(systemName: "list.bullet.rectangle")
                    .font(.system(size: 18))
                    .foregroundColor(AppTheme.colors.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LocalizedStringKey("mall_orders"))
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 10)
    }

    var channelTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 24) {
                ForEach(state.channels) { channel in
                    Button {
                        intent.onSelectChannel(code: channel.code)
                    } label: {
                        VStack(spacing: 6) {
                            Text(channel.name)
                                .font(.system(size: 15, weight: state.selectedChannelCode == channel.code ? .bold : .regular))
                                .foregroundColor(state.selectedChannelCode == channel.code ? AppTheme.colors.textPrimary : AppTheme.colors.textSecondary)
                            AppIndicatorBar(isActive: state.selectedChannelCode == channel.code,
                                                activeWidth: 12,
                                                height: 3,
                                                inactiveColor: .clear)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    var channelContent: some View {
        if !state.keyword.isEmpty {
            MallPage.Products(model: model, intent: intent)
        } else {
            // 子视图以 `@ObservedObject` 直接观察 model：若只传协议引用，SwiftUI 会判定入参未变化
            // 而跳过子视图 body 重算（表现为只有频道标签刷新、内容区永远空白）。
            switch state.channelBody {
            case .recommend:
                MallPage.Recommend(model: model, intent: intent)
            case .category:
                MallPage.Category(model: model, intent: intent)
            case .products, .search:
                MallPage.Products(model: model, intent: intent)
            }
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
        .navigationBarHidden(true)
    }
}
