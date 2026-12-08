//
//  CommunityGroupView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

/// 社群详情（IOS-APP-SPEC设计 §34.7）：群头像 / 名称 / 车型 / 成员数 / 描述 + 只读帖子列表。
///
/// 公开只读：非成员与匿名均可浏览；群内发帖、置顶、成员治理由服务端限制，客户端不提供入口。
struct CommunityGroupView: View {
    @StateObject var container: MviContainer<CommunityGroupIntentProtocol, CommunityGroupModelStateProtocol>

    private var intent: CommunityGroupIntentProtocol { container.intent }
    private var state: CommunityGroupModelStateProtocol { container.model }

    var body: some View {
        ZStack(alignment: .top) {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(1.6)
            case .content:
                if let group = state.group {
                    content(group)
                }
            case let .error(failure):
                error(failure)
            }

            if let failure = state.presentationError {
                ExploreInlineErrorBanner(message: failure.localizedKey,
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.dismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .background(AppTheme.colors.background)
        .onAppear { intent.viewOnAppear() }
        .modifier(CommunityGroupRouter(subjects: state.routerSubject, intent: intent))
    }

    // MARK: - 内容

    private func content(_ group: CommunityGroupViewState) -> some View {
        VStack(spacing: 0) {
            if let name = group.name, !name.isEmpty {
                TopBackTitleBar(title: name)
            } else {
                TopBackTitleBar(titleLocal: L10n.community_group_title)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.layout.sectionSpacing) {
                    header(group)
                    postsSection(group)
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
            }
            .scrollIndicators(.hidden)
        }
        .appScreenBackground()
    }

    private func header(_ group: CommunityGroupViewState) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ExploreAvatarView(url: group.avatarURL, size: 64)

            VStack(alignment: .leading, spacing: 6) {
                if let name = group.name, !name.isEmpty {
                    Text(name)
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    if let vehicleSeriesName = group.vehicleSeriesName, !vehicleSeriesName.isEmpty {
                        tag(vehicleSeriesName)
                    }
                    if let groupType = group.groupType, !groupType.isEmpty {
                        tag(Self.groupTypeTitle(groupType))
                    }
                    Text(String(format: NSLocalizedString("community_member_count", comment: ""),
                                group.memberCount))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .monospacedDigit()
                }

                if let description = group.description, !description.isEmpty {
                    Text(description)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(AppTheme.layout.spacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle(radius: AppTheme.layout.radiusCard)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.brand)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(AppTheme.colors.brand.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard, style: .continuous))
    }

    @ViewBuilder
    private func postsSection(_ group: CommunityGroupViewState) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
            Text(L10n.community_group_posts)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)

            if let posts = state.posts {
                if posts.items.isEmpty {
                    CommunityPage.CommunityEmptyHint(message: L10n.community_empty_group_posts)
                } else {
                    ForEach(posts.items) { item in
                        CommunityPostCard(item: item,
                                          action: { _ in intent.onTapPost(postId: item.postId) })
                    }

                    if posts.hasMore {
                        if state.isLoadingMore {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AppTheme.colors.brand)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        } else {
                            Button(action: { intent.loadMorePosts() }) {
                                Text(L10n.community_load_more)
                            }
                            .buttonStyle(AppSecondaryButtonStyle())
                            .frame(maxWidth: 240)
                        }
                    }
                }
            } else {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            }
        }
    }

    private func error(_ failure: CommunityFailure) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_group_title)
            ExploreStatusView(icon: "person.3",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        }
        .appScreenBackground()
    }

    /// 群类型展示词表：未识别值展示原值（不猜测、不翻译）
    static func groupTypeTitle(_ raw: String) -> String {
        switch raw.uppercased() {
        case "CAR_FRIEND":
            return NSLocalizedString("community_group_type_car_friend", comment: "")
        case "INTEREST":
            return NSLocalizedString("community_group_type_interest", comment: "")
        default:
            return raw
        }
    }
}
