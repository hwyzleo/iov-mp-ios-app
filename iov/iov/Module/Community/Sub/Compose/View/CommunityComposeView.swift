//
//  CommunityComposeView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Kingfisher
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 发帖 / 编辑 / 转发页（IOS-APP-SPEC设计 §40.6 / §40.8）。
///
/// 三模式共用同一表单：
/// - `create`：正文（≤500 字）+ 图片多选；
/// - `edit`：进入时按 `postId` 拉详情预填正文与原图，提交 `PUT /post/{postId}`；
/// - `repost`：展示原帖摘要，仅填附言（可空），提交 `POST /post/{postId}/repost`。
///
/// 图片逐张走「申请预签名 → 直传 → 完成确认」，单张失败可重试 / 移除，不阻塞整单；
/// 成功后页内展示「已提交，待审核」约 1 秒再自动关闭返回上一页。
struct CommunityComposeView: View {

    @StateObject var container: MviContainer<CommunityComposeIntentProtocol, CommunityComposeModelStateProtocol>

    private var intent: CommunityComposeIntentProtocol { container.intent }
    private var state: CommunityComposeModelStateProtocol { container.model }

    @Environment(\.dismiss) private var dismiss

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isLoadingPickedImages = false
    @State private var showsLocationPicker = false
    @State private var editorFocused = false

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                TopBackTitleBar(titleLocal: titleKey, action: { intent.close() })
                content
            }

            if let rejection = state.imageRejection {
                ExploreInlineErrorBanner(message: LocalizedStringKey(rejection.messageKey),
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.dismissImageRejection() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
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
        .animation(.easeInOut(duration: 0.2), value: state.imageRejection)
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .background(AppTheme.colors.background)
        .appScreenBackground()
        .onAppear { intent.viewOnAppear() }
        .overlay(alignment: .bottom) {
            if let toast = state.toast {
                toastView(toast)
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.toast)
        .onChange(of: state.toast) { toast in
            guard toast != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                intent.onSuccessToastDismissed()
            }
        }
        .fullScreenCover(isPresented: $showsLocationPicker) {
            CommunityLocationPickerView(initialLocation: state.location) { location in
                intent.onSelectLocation(location)
            }
        }
        .sheet(isPresented: topicPickerBinding) {
            CommunityTopicPickerView(topics: state.topics,
                                    state: state.topicsState,
                                    hasMore: state.topicsHasMore,
                                    isLoadingMore: state.isLoadingMoreTopics,
                                    loadMoreError: state.topicsLoadMoreError,
                                    insertionFailure: state.topicInsertionFailure,
                                    isAdded: { state.isTopicAdded($0) },
                                    onSelect: { intent.onSelectTopic($0) },
                                    onLoadMore: { intent.onLoadMoreTopics() },
                                    onRetry: { intent.onRetryTopics() },
                                    onDismissInsertionError: { intent.onDismissTopicInsertionFailure() },
                                    onClose: { intent.onDismissTopicPicker() })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state.contentState {
        case .loading:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .scaleEffect(1.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .content:
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppTheme.layout.sectionSpacing) {
                        if state.mode.isRepost, let original = state.originalPost {
                            repostOriginal(original)
                        }

                        editor

                        if state.mode.allowsImages {
                            imageSection
                        } else {
                            Text(L10n.community_compose_repost_no_image)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }

                        if state.mode.allowsLocation {
                            locationSection
                        }

                        if state.mode.allowsTopics {
                            topicSection
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)

                submitBar
            }
        case let .error(failure):
            ExploreStatusView(icon: "square.and.pencil",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.viewOnAppear() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// 转发：原帖精简展示（复用帖子卡片，点击不再跳转）
    private func repostOriginal(_ post: ExplorePostItemViewState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.community_compose_repost_original)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
            CommunityPostCard(item: post, action: { _ in })
                .appCardStyle()
        }
    }

    // MARK: - 正文

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                CommunityComposeTextView(text: textBinding,
                                         cursorOffset: cursorBinding,
                                         isFocused: $editorFocused,
                                         textColor: UIColor(AppTheme.colors.textPrimary),
                                         tintColor: UIColor(AppTheme.colors.brand))
                    .frame(minHeight: 160)

                if state.text.isEmpty {
                    Text(state.mode.isRepost
                         ? L10n.community_compose_repost_placeholder
                         : L10n.community_compose_placeholder)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }
            }
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )

            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Text(String(format: NSLocalizedString("community_compose_counter", comment: ""),
                            state.text.count,
                            CommunityComposeRules.maxContentLength))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(isContentTooLong ? AppTheme.colors.danger : AppTheme.colors.textTertiary)
            }

            if isContentTooLong {
                Text(L10n.community_compose_error_text_too_long)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.danger)
            }
        }
    }

    private var isContentTooLong: Bool {
        return CommunityComposeRules.isContentTooLong(state.text)
    }

    // MARK: - 位置（IOS-APP-DSN-CR-039 §47.6）

    private var locationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.community_location_section_title)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)

            if let location = state.location, location.hasDisplayText {
                selectedLocationRow(location)
            } else {
                addLocationButton
            }
        }
    }

    private func selectedLocationRow(_ location: CommunityPostLocation) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: { showsLocationPicker = true }) {
                HStack(alignment: .top, spacing: 8) {
                    AppIcon(systemName: "mappin.and.ellipse", size: 16, tint: AppTheme.colors.brand)
                    VStack(alignment: .leading, spacing: 3) {
                        if !location.name.isEmpty {
                            Text(location.name)
                                .font(AppTheme.fonts.body.weight(.semibold))
                                .foregroundColor(AppTheme.colors.textPrimary)
                                .multilineTextAlignment(.leading)
                        }
                        if !location.address.isEmpty, location.address != location.name {
                            Text(location.address)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textSecondary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: { intent.onClearLocation() }) {
                AppIcon(systemName: "xmark", size: 12, tint: AppTheme.colors.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(AppTheme.colors.surface1)
                    .clipShape(Circle())
                    .overlay(
                        Circle().strokeBorder(AppTheme.colors.border,
                                              lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.community_location_clear))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
    }

    private var addLocationButton: some View {
        Button(action: { showsLocationPicker = true }) {
            HStack(spacing: 8) {
                AppIcon(systemName: "mappin.and.ellipse", size: 16, tint: AppTheme.colors.brand)
                Text(L10n.community_location_add)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Spacer(minLength: 0)
                AppIcon(systemName: "chevron.right", size: 12, tint: AppTheme.colors.textTertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.community_location_add))
    }

    private var textBinding: Binding<String> {
        Binding(get: { state.text }, set: { intent.updateText($0) })
    }

    private var cursorBinding: Binding<Int> {
        Binding(get: { state.cursorOffset }, set: { intent.onUpdateCursorOffset($0) })
    }

    private var topicPickerBinding: Binding<Bool> {
        Binding(get: { state.showsTopicPicker }, set: { newValue in
            if !newValue { intent.onDismissTopicPicker() }
        })
    }

    // MARK: - 话题（IOS-APP-DSN-CR-040 §48.4 / §48.6）

    /// 话题入口：位于地点下方，`#` 图标 +「添加话题」，点击弹出话题选择器
    private var topicSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.community_topic_section_title)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)

            Button(action: {
                editorFocused = false
                intent.onOpenTopicPicker()
            }) {
                HStack(spacing: 8) {
                    Text("#")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(AppTheme.colors.brand)
                        .frame(width: 22, alignment: .center)
                    Text(L10n.community_topic_add)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    Spacer(minLength: 0)
                    AppIcon(systemName: "chevron.right", size: 12, tint: AppTheme.colors.textTertiary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.community_topic_add))
        }
    }

    // MARK: - 图片

    private var imageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L10n.community_compose_images_title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                Text(String(format: NSLocalizedString("community_compose_image_count", comment: ""),
                            state.images.count,
                            CommunityComposeRules.maxImageCount))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
                Spacer(minLength: 0)
            }

            LazyVGrid(columns: imageColumns, spacing: 8) {
                ForEach(state.images) { image in
                    imageTile(image)
                }
                if state.remainingImageSlots > 0 {
                    pickerTile
                }
            }
        }
    }

    private var imageColumns: [GridItem] {
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    }

    /// 单张图片瓦片。
    ///
    /// 尺寸纪律：`Color.clear.aspectRatio(1, .fit)` 只用来**占位**，图片与状态层全部作为
    /// overlay 铺在占位方块内，最后统一 `clipped()` + 圆角裁切。
    /// 若直接给 `Image.scaledToFill()` 上 `aspectRatio(.fill)`，图片的固有尺寸会撑破网格、
    /// 压住相邻文字与「添加」瓦片（历史缺陷）。
    private func imageTile(_ image: CommunityComposeImageViewState) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { imageContent(image) }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
            .overlay { imageStatusLayer(image) }
            .overlay(alignment: .topTrailing) { removeImageButton(image) }
            .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func imageContent(_ image: CommunityComposeImageViewState) -> some View {
        if let uiImage = UIImage(data: image.data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else if let accessURL = image.accessURL {
            // 编辑预填：原图已是服务端地址，无需重新上传
            KFImage(accessURL)
                .placeholder { imagePlaceholder }
                .resizable()
                .scaledToFill()
        } else {
            imagePlaceholder
        }
    }

    private var imagePlaceholder: some View {
        ZStack {
            AppTheme.colors.surface2
            AppIcon(systemName: "photo", size: 20, tint: AppTheme.colors.textTertiary)
        }
    }

    /// 上传中 / 失败状态层：铺满整个瓦片，不参与瓦片尺寸计算
    @ViewBuilder
    private func imageStatusLayer(_ image: CommunityComposeImageViewState) -> some View {
        switch image.state {
        case .pending, .uploading:
            ZStack {
                AppTheme.colors.maskSoft
                VStack(spacing: 6) {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.textPrimary)
                    Text(L10n.community_compose_uploading)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textPrimary)
                }
            }
        case .failed:
            Button(action: { intent.retryImage(id: image.id) }) {
                ZStack {
                    AppTheme.colors.mask
                    VStack(spacing: 6) {
                        AppIcon(systemName: "arrow.clockwise", size: 18, tint: AppTheme.colors.warning)
                        Text(L10n.community_compose_image_retry)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.warning)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.community_compose_image_retry))
        case .uploaded:
            EmptyView()
        }
    }

    private func removeImageButton(_ image: CommunityComposeImageViewState) -> some View {
        Button(action: { intent.removeImage(id: image.id) }) {
            AppIcon(systemName: "xmark", size: 10, tint: AppTheme.colors.textPrimary)
                .frame(width: 22, height: 22)
                .background(AppTheme.colors.maskOpaque)
                .clipShape(Circle())
                .overlay(
                    Circle().strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
                .shadow(color: AppTheme.colors.shadow, radius: 4, y: 1)
                .padding(4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.community_compose_image_remove))
    }

    /// 添加图片瓦片：与图片瓦片同尺寸的虚线方块，不覆盖任何已选图片
    private var pickerTile: some View {
        PhotosPicker(selection: $pickerItems,
                     maxSelectionCount: max(state.remainingImageSlots, 1),
                     matching: .images,
                     photoLibrary: .shared()) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    VStack(spacing: 6) {
                        if isLoadingPickedImages {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AppTheme.colors.brand)
                        } else {
                            AppIcon(systemName: "plus", size: 20, tint: AppTheme.colors.textSecondary)
                            Text(L10n.community_compose_add_image)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textSecondary)
                        }
                    }
                }
                .background(AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                        .strokeBorder(AppTheme.colors.borderStrong,
                                      style: StrokeStyle(lineWidth: AppTheme.layout.borderWidth, dash: [4, 4]))
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L10n.community_compose_add_image))
        .onChange(of: pickerItems) { items in
            guard !items.isEmpty else { return }
            pickerItems = []
            loadPickedImages(items)
        }
    }

    /// 选图 → 本地校验 / 规范化（HEIC 等转 JPEG）→ 交给 Intent 逐张上传
    private func loadPickedImages(_ items: [PhotosPickerItem]) {
        isLoadingPickedImages = true
        Task {
            var payloads: [CommunityComposeImagePayload] = []
            var rejection: CommunityComposeImageRejection?
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    if rejection == nil { rejection = .unsupportedType }
                    continue
                }
                let contentType = item.supportedContentTypes.first
                let prepared = CommunityComposeImageProcessor.prepare(
                    data: data,
                    contentType: contentType?.preferredMIMEType,
                    filename: contentType?.preferredFilenameExtension
                )
                switch prepared {
                case let .success(payload):
                    payloads.append(payload)
                case let .failure(reason):
                    if rejection == nil { rejection = reason }
                }
            }
            await MainActor.run {
                isLoadingPickedImages = false
                intent.addImages(payloads)
                if let rejection = rejection {
                    intent.reportImageRejection(rejection)
                }
            }
        }
    }

    // MARK: - 提交

    private var submitBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppTheme.colors.border)
                .frame(height: 1)

            Button(action: { editorFocused = false; intent.submit() }) {
                Group {
                    if state.isSubmitting {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.onBrand)
                    } else {
                        Text(submitTitle)
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.onBrand)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(AppTheme.colors.brand)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!state.canSubmit)
            .opacity(state.canSubmit ? 1 : 0.45)
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        .background(AppTheme.colors.surface1)
    }

    private var submitTitle: LocalizedStringKey {
        if state.mode.isRepost {
            return L10n.community_compose_submit_repost
        }
        if state.mode.isEdit {
            return L10n.community_compose_submit_edit
        }
        return L10n.community_compose_submit
    }

    private var titleKey: LocalizedStringKey {
        if state.mode.isRepost {
            return L10n.community_compose_title_repost
        }
        if state.mode.isEdit {
            return L10n.community_compose_title_edit
        }
        return L10n.community_compose_title_create
    }

    // MARK: - 成功提示

    private func toastView(_ toast: CommunityComposeTypes.Model.Toast) -> some View {
        CommunityToastView(message: toast == .updatedPending
                           ? L10n.community_compose_toast_updated
                           : L10n.community_compose_toast_submitted)
    }
}
