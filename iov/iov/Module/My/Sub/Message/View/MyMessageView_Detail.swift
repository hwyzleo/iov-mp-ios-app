//
//  MyMessageView_Detail.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI

extension MyMessageView {

    /// 消息详情（`GET /{id}`；默认不自动标记已读，已读需显式操作）
    struct Detail: View {
        let state: MyMessageTypes.Model.DetailState
        let isBusy: Bool
        var onClose: () -> Void
        var onRetry: () -> Void
        var onMarkRead: (Int64) -> Void
        var onDelete: (Int64) -> Void
        var onOpenDeepLink: (String?) -> Void

        @State private var showDeleteConfirm = false

        var body: some View {
            VStack(spacing: 0) {
                header
                switch state {
                case .loading:
                    Spacer()
                    MyMessageView.LoadingView()
                    Spacer()
                case let .error(failure):
                    Spacer()
                    MyMessageView.ErrorState(failure: failure) { onRetry() }
                    Spacer()
                case let .content(item):
                    content(item)
                    actions(item)
                }
            }
            .background(AppTheme.colors.background)
            .alert(LocalizedStringKey("message_delete_confirm_title"), isPresented: $showDeleteConfirm) {
                Button(LocalizedStringKey("cancel"), role: .cancel) {}
                Button(LocalizedStringKey("delete"), role: .destructive) {
                    if case let .content(item) = state { onDelete(item.messageId) }
                }
            } message: {
                Text(LocalizedStringKey("message_delete_confirm_message"))
            }
        }

        private var header: some View {
            ZStack {
                Text(LocalizedStringKey("message_detail"))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image("cross")
                            .resizable()
                            .renderingMode(.template)
                            .frame(width: 20, height: 20)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, AppTheme.layout.margin)
        }

        private func content(_ item: MessageItem) -> some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(item.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        if !item.categoryName.isEmpty {
                            Text(item.categoryName)
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.colors.brand)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(AppTheme.colors.fillEmphasis)
                                .cornerRadius(AppTheme.layout.radiusBadge)
                        }
                        if !item.read {
                            Text(LocalizedStringKey("message_unread"))
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.colors.brand)
                        }
                        Spacer(minLength: 0)
                        Text(MessagePresenter.timeText(item.publishDate))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }

                    Divider().background(AppTheme.colors.borderSubtle)

                    // 正文是纯文本（UMP 只存渲染后纯文本，换行以 \n 保留），不走 HTML 渲染
                    Text(item.content)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)

                    if let deepLink = item.deepLink, MessageDeepLinkResolver.resolve(deepLink) != nil {
                        Button(action: { onOpenDeepLink(deepLink) }) {
                            Text(LocalizedStringKey("message_open_link"))
                                .font(AppTheme.fonts.body)
                                .foregroundColor(AppTheme.colors.brand)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard)
                                        .stroke(AppTheme.colors.brand, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
        }

        private func actions(_ item: MessageItem) -> some View {
            HStack(spacing: 12) {
                if !item.read {
                    Button(action: { onMarkRead(item.messageId) }) {
                        Text(LocalizedStringKey("message_mark_read"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(AppTheme.colors.onBrand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AppTheme.colors.brand)
                            .cornerRadius(AppTheme.layout.radiusPanel)
                    }
                    .buttonStyle(.plain)
                    .disabled(isBusy)
                }

                Button(action: { showDeleteConfirm = true }) {
                    Text(LocalizedStringKey("message_delete"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel)
                                .stroke(AppTheme.colors.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 10)
        }
    }
}
