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
/// 视觉：顶部概览与正文直接置于页面背景，处理结果用品牌竖条强调，提交信息合并为单个信息卡，
/// 截图区直接置于背景，避免每段内容各自套卡片的割裂感。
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
            VStack(alignment: .leading, spacing: AppTheme.layout.sectionSpacing) {
                overviewSection(detail)
                contentSection(detail)
                resultSection(detail)
                infoCard(detail)
                if !state.images.isEmpty {
                    imagesSection
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .refreshable { intent.onRefresh() }
    }

    // MARK: - 顶部概览（无卡片）

    private func overviewSection(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                FeedbackStatusBadge(status: detail.status)
                Spacer(minLength: 0)
                Text(detail.feedbackNo)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
                    .textSelection(.enabled)
            }
            Text(overviewMetaText(detail))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 类型与提交时间合并为简洁一行（如 `功能问题 · 2026-12-29 10:00`）。
    private func overviewMetaText(_ detail: FeedbackDetailDTO) -> String {
        let typeText = FeedbackViewStateMapper.typeDisplayText(detail.type)
        guard let time = FeedbackViewStateMapper.timeText(detail.createdAt) else {
            return typeText
        }
        return "\(typeText) · \(time)"
    }

    // MARK: - 反馈内容（无卡片）

    private func contentSection(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.feedback_detail_content)
            // 普通文本原样展示：保留换行、不解释 HTML、不注入脚本
            Text(detail.content)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 处理结果（品牌竖条强调块，非卡片）

    private func resultSection(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.feedback_detail_handle_result)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            if let result = FeedbackViewStateMapper.handleResultText(detail) {
                Text(result)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else {
                Text(L10n.feedback_detail_handle_result_empty)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Text(L10n.feedback_detail_handle_result_empty_hint)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, AppTheme.layout.cardPadding + 12)
        .padding(.trailing, AppTheme.layout.cardPadding)
        .padding(.vertical, AppTheme.layout.cardPadding)
        .background(AppTheme.colors.surface2)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppTheme.colors.brand)
                .frame(width: 3)
        }
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - 提交信息（统一单个信息卡）

    private func infoCard(_ detail: FeedbackDetailDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FeedbackFieldRow(titleKey: "feedback_detail_type",
                             value: FeedbackViewStateMapper.typeDisplayText(detail.type))
            if let time = FeedbackViewStateMapper.timeText(detail.createdAt) {
                Divider().background(AppTheme.colors.borderSubtle)
                FeedbackFieldRow(titleKey: "feedback_detail_submitted_at", value: time)
            }
            Divider().background(AppTheme.colors.borderSubtle)
            contactRow(detail)
            Divider().background(AppTheme.colors.borderSubtle)
            FeedbackFieldRow(titleKey: "feedback_detail_feedback_no", value: detail.feedbackNo)
        }
        .appCardStyle()
    }

    private func contactRow(_ detail: FeedbackDetailDTO) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(L10n.feedback_detail_contact)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
            Spacer(minLength: 8)
            if let contact = FeedbackViewStateMapper.contactText(detail) {
                Text(contact)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else {
                Text(L10n.feedback_detail_contact_empty)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
    }

    // MARK: - 截图（无卡片）

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.feedback_detail_images)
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
    }

    // MARK: - 区块小标题

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous)
                .fill(AppTheme.colors.brand)
                .frame(width: 3, height: 14)
            Text(title)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer(minLength: 0)
        }
    }
}

#if DEBUG
struct FeedbackDetailView_Previews: PreviewProvider {
    static var previews: some View {
        FeedbackDetailView.build(feedbackNo: "cfb_1")
    }
}
#endif
