//
//  FeedbackDetailView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

/// 反馈详情（IOS-APP-DSN-CR-046 §1/§3）。
///
/// 展示反馈编号、类型、状态、提交时间、完整内容（普通文本，不解析 HTML）、
/// 联系方式（空显示未填写）、用户可见处理结果（空态说明）、截图（签名 URL 仅内存加载，过期刷新）。
/// 不展示内部备注 / 分类 / 处理人 / 操作记录。
struct FeedbackDetailView: View {

    @StateObject var container: MviContainer<FeedbackDetailIntentProtocol, FeedbackDetailModelStateProtocol>
    private var intent: FeedbackDetailIntentProtocol { container.intent }
    private var state: FeedbackDetailModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.feedback_detail_title, action: { intent.close() })

            if let banner = state.bannerError {
                FeedbackMessageBanner(text: banner.localizedMessage) { intent.onDismissBanner() }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .onReceive(AppGlobalState.shared.$isLogin.dropFirst()) { _ in
            intent.onContextChanged()
        }
    }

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
        case let .error(failure):
            ExploreStatusView(icon: "exclamationmark.triangle",
                              message: LocalizedStringKey(failure.messageKey),
                              actionTitle: L10n.feedback_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .content:
            if let detail = state.detail {
                detailContent(detail)
            } else {
                ExploreStatusView(icon: "exclamationmark.triangle",
                                  message: L10n.feedback_error_invalid_response,
                                  actionTitle: L10n.feedback_retry,
                                  iconColor: AppTheme.colors.warning,
                                  action: { intent.onRetry() })
            }
        }
    }

    private func detailContent(_ detail: FeedbackDetailDTO) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerCard(detail)
                contentCard(detail)
                resultCard(detail)
                contactCard(detail)
                if !state.images.isEmpty {
                    imagesCard
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .refreshable { intent.onRefresh() }
    }

    private func headerCard(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                FeedbackStatusBadge(status: detail.status)
                Spacer(minLength: 0)
                Text(detail.feedbackNo)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
                    .textSelection(.enabled)
            }
            FeedbackFieldRow(titleKey: "feedback_detail_type",
                             value: FeedbackViewStateMapper.typeDisplayText(detail.type))
            if let time = FeedbackViewStateMapper.timeText(detail.createdAt) {
                FeedbackFieldRow(titleKey: "feedback_detail_submitted_at", value: time)
            }
        }
        .appCardStyle()
    }

    private func contentCard(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.feedback_detail_content)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            // 普通文本原样展示：保留换行、不解释 HTML、不注入脚本
            Text(detail.content)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    private func resultCard(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.feedback_detail_handle_result)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            if let result = FeedbackViewStateMapper.handleResultText(detail) {
                Text(result)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else {
                Text(L10n.feedback_detail_handle_result_empty)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Text(L10n.feedback_detail_handle_result_empty_hint)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    private func contactCard(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.feedback_detail_contact)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            if let contact = FeedbackViewStateMapper.contactText(detail) {
                Text(contact)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .textSelection(.enabled)
            } else {
                Text(L10n.feedback_detail_contact_empty)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    private var imagesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.feedback_detail_images)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(state.images, id: \.imageId) { image in
                    FeedbackRemoteImageView(image: image)
                }
            }
            Text(L10n.feedback_detail_image_expired_hint)
                .font(.system(size: 11))
                .foregroundColor(AppTheme.colors.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }
}

#if DEBUG
struct FeedbackDetailView_Previews: PreviewProvider {
    static var previews: some View {
        FeedbackDetailView.build(feedbackNo: "cfb_1")
    }
}
#endif
