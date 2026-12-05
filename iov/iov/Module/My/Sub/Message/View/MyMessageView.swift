//
//  MyMessageView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI

/// 消息中心（IOS-APP-DSN-CR-022 §30）。
///
/// 数据全部来自 UMR `/api/mobile/message/v1`：
/// 分类导航 + 未读角标、游标分页列表、详情（默认不自动已读）、单条/全部已读、逻辑删除、deepLink 白名单。
struct MyMessageView: View {

    @StateObject var container: MviContainer<MyMessageIntentProtocol, MyMessageModelStateProtocol>
    private var intent: MyMessageIntentProtocol { container.intent }
    private var state: MyMessageModelStateProtocol { container.model }

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            categoryChips
            if let banner = state.bannerError {
                MyMessageView.ErrorBanner(failure: banner, dismiss: { intent.onDismissBanner() })
                    .padding(.top, 8)
            }
            content
        }
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .onChange(of: state.toast) { toast in
            guard toast != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                intent.onDismissToast()
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = state.toast {
                MyMessageView.ToastView(toast: toast)
                    .padding(.bottom, 40)
            }
        }
        .sheet(isPresented: detailPresented) {
            MyMessageView.Detail(
                state: state.detailState ?? .loading,
                isBusy: state.detailMessageId.map { state.isBusy($0) } ?? false,
                onClose: { intent.onCloseDetail() },
                onRetry: { intent.onRetryDetail() },
                onMarkRead: { messageId in intent.onMarkRead(messageId: messageId) },
                onDelete: { messageId in intent.onDelete(messageId: messageId) },
                onOpenDeepLink: { intent.onOpenDeepLink($0) }
            )
        }
        .modifier(MyMessageRouter(
            subjects: state.routerSubject,
            intent: intent
        ))
    }

    // MARK: - 顶部栏

    private var header: some View {
        ZStack {
            Text(LocalizedStringKey("message_center"))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
                .lineLimit(1)
            HStack {
                Button(action: { dismiss() }) {
                    Image("icon_arrow_left")
                        .resizable()
                        .renderingMode(.template)
                        .frame(width: 24, height: 24)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: { intent.onMarkAllRead() }) {
                    Text(LocalizedStringKey("message_mark_all_read"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(canMarkAllRead ? AppTheme.colors.brand : AppTheme.colors.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(!canMarkAllRead || state.isMarkingAllRead)
            }
        }
        .frame(height: 44)
        .padding(.horizontal, AppTheme.layout.margin)
    }

    private var canMarkAllRead: Bool {
        state.unreadTotal > 0 && !state.isMarkingAllRead
    }

    // MARK: - 分类导航

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(state.chips) { chip in
                    MyMessageView.Chip(
                        chip: chip,
                        selected: state.selectedCategoryCode == chip.code,
                        action: { intent.onSelectCategory(chip.code) }
                    )
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 8)
        }
        .opacity(state.contentState == .loginRequired ? 0.4 : 1)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state.contentState {
        case .loading:
            Spacer()
            MyMessageView.LoadingView()
            Spacer()
        case .loginRequired:
            Spacer()
            MyMessageView.LoginRequired { intent.onRequireLogin() }
            Spacer()
        case let .error(failure):
            Spacer()
            MyMessageView.ErrorState(failure: failure) { intent.onRetry() }
            Spacer()
        case .content:
            messageList
        }
    }

    @ViewBuilder
    private var messageList: some View {
        if state.messages.isEmpty {
            ScrollView {
                MyMessageView.EmptyState()
            }
            .refreshable { intent.onRefresh() }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.messages, id: \.messageId) { item in
                        MyMessageView.Row(
                            item: item,
                            isBusy: state.isBusy(item.messageId),
                            onTap: { intent.onOpenDetail(messageId: item.messageId) }
                        )
                        .onAppear {
                            // 最后一条出现时按 nextCursor 追加（去重与防重复由 Intent 保证）
                            guard state.hasMore,
                                  !state.isLoadingMore,
                                  item.messageId == state.messages.last?.messageId else { return }
                            intent.onLoadMore()
                        }
                    }
                    if state.hasMore || state.isLoadingMore {
                        MyMessageView.LoadMoreFooter(isLoading: state.isLoadingMore)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 8)
            }
            .refreshable { intent.onRefresh() }
        }
    }

    // MARK: - 详情弹层

    private var detailPresented: Binding<Bool> {
        Binding(
            get: { state.detailState != nil },
            set: { presented in
                if !presented { intent.onCloseDetail() }
            }
        )
    }
}

// MARK: - 预览

#if DEBUG
struct MyMessageView_Previews: PreviewProvider {
    static var previews: some View {
        MyMessageView.build()
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
#endif
