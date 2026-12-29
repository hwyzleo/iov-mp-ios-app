//
//  FeedbackFormView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 意见反馈提交表单（IOS-APP-DSN-CR-046 §1/§3）。
///
/// 字段：类型必选 / 内容（trim 后 1..1000 Unicode 码点）/ 联系方式（选填 ≤100）/ 截图（≤4，≤10MiB）；
/// 截图逐张「申请 → 预签名直传 → 确认」，可预览 / 移除 / 失败重试；
/// 提交中禁用按钮，成功展示反馈编号并可查看详情 / 返回，失败保留草稿与同键重试。
struct FeedbackFormView: View {

    @StateObject var container: MviContainer<FeedbackFormIntentProtocol, FeedbackFormModelStateProtocol>
    @StateObject private var login = FeedbackLoginCoordinator()

    private var intent: FeedbackFormIntentProtocol { container.intent }
    private var state: FeedbackFormModelStateProtocol { container.model }

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isLoadingPickedImages = false
    @State private var previewImage: FeedbackFormImage?
    @State private var loginHintMessage: String?

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                topBar
                if let feedbackNo = state.submittedFeedbackNo {
                    successContent(feedbackNo: feedbackNo)
                } else {
                    formContent
                }
            }

            if let hint = loginHintMessage {
                FeedbackToastView(message: hint)
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 56)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear {
            login.onLoginCancelled = {
                loginHintMessage = NSLocalizedString("feedback_login_cancelled_hint", comment: "")
            }
            intent.viewOnAppear()
        }
        .onChange(of: loginHintMessage) { message in
            guard let message = message else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                if loginHintMessage == message { loginHintMessage = nil }
            }
        }
        .onReceive(AppGlobalState.shared.$isLogin.dropFirst()) { _ in
            // 登录态 / 账号切换 / 会话失效：清理草稿与上下文
            intent.onContextChanged()
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .fullScreenCover(item: $previewImage) { image in
            FeedbackImagePreviewView(image: UIImage(data: image.data)) {
                previewImage = nil
            }
        }
    }

    // MARK: - 顶部

    private var topBar: some View {
        ZStack {
            TopBackTitleBar(titleLocal: L10n.feedback, action: { intent.close() })
            HStack {
                Spacer()
                Button(action: { intent.onTapMyFeedback() }) {
                    Text(L10n.feedback_my_list)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppTheme.layout.margin)
        }
    }

    // MARK: - 表单

    private var formContent: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    hintBanners
                    typeCard
                    contentCard
                    contactCard
                    imagesCard
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            submitBar
        }
    }

    @ViewBuilder
    private var hintBanners: some View {
        if state.contentCodePointCount > FeedbackPolicy.maxContentLength {
            FeedbackMessageBanner(text: FeedbackValidationError.contentTooLong.localizedMessage) {
                intent.onContentChange(String(state.content.prefix(FeedbackPolicy.maxContentLength)))
            }
        }
        if FeedbackPolicy.codePointCount(FeedbackPolicy.trimmed(state.contact)) > FeedbackPolicy.maxContactLength {
            FeedbackMessageBanner(text: FeedbackValidationError.contactTooLong.localizedMessage) {
                intent.onDismissHint()
            }
        }
        if state.type == nil {
            FeedbackMessageBanner(text: FeedbackValidationError.typeRequired.localizedMessage) {
                intent.onDismissHint()
            }
        }
        if let failure = state.bannerError {
            let message = state.resultUnknown
                ? NSLocalizedString("feedback_result_unknown", comment: "")
                : failure.localizedMessage
            FeedbackMessageBanner(text: message) { intent.onDismissHint() }
        } else if state.resultUnknown {
            FeedbackMessageBanner(text: NSLocalizedString("feedback_result_unknown", comment: "")) {
                intent.onDismissHint()
            }
        }
        if state.blockingImageError {
            FeedbackMessageBanner(text: NSLocalizedString("feedback_validation_images_not_ready", comment: "")) {
                intent.onDismissHint()
            }
        }
        if let rejection = state.imageRejection {
            FeedbackMessageBanner(text: rejection.localizedMessage) { intent.onDismissHint() }
        }
        if let validation = state.validationError {
            FeedbackMessageBanner(text: validation.localizedMessage) { intent.onDismissHint() }
        }
    }

    private var typeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            fieldTitle("feedback_type_label", required: true)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(FeedbackType.allSelectable, id: \.rawValue) { type in
                    let selected = state.type == type
                    Button(action: { intent.onSelectType(type) }) {
                        Text(LocalizedStringKey(FeedbackViewStateMapper.typeTitleKey(type)))
                            .font(AppTheme.fonts.subtext.weight(selected ? .semibold : .regular))
                            .foregroundColor(selected ? AppTheme.colors.brand : AppTheme.colors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(selected ? AppTheme.colors.fillEmphasis : AppTheme.colors.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                                    .strokeBorder(selected ? AppTheme.colors.brand : AppTheme.colors.border,
                                                  lineWidth: AppTheme.layout.borderWidth)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .appCardStyle()
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                fieldTitle("feedback_content_label", required: true)
                Spacer()
                Text(String(format: NSLocalizedString("feedback_content_count_format", comment: ""),
                            state.contentCodePointCount))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(state.contentCodePointCount > FeedbackPolicy.maxContentLength
                                     ? AppTheme.colors.danger
                                     : AppTheme.colors.textTertiary)
            }
            ZStack(alignment: .topLeading) {
                if state.content.isEmpty {
                    Text(LocalizedStringKey("feedback_content_placeholder"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(get: { state.content },
                                         set: { intent.onContentChange($0) }))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .scrollContentBackground(.hidden)
                    .background(AppTheme.colors.surface2)
                    .frame(minHeight: 140)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                            .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
            }
        }
        .appCardStyle()
    }

    private var contactCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                fieldTitle("feedback_contact_label", required: false)
                Spacer()
                Text(String(format: NSLocalizedString("feedback_contact_count_format", comment: ""),
                            FeedbackPolicy.codePointCount(FeedbackPolicy.trimmed(state.contact))))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            TextField("", text: Binding(get: { state.contact },
                                        set: { intent.onContactChange($0) }),
                      prompt: Text(LocalizedStringKey("feedback_contact_placeholder")))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
        }
        .appCardStyle()
    }

    private var imagesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                fieldTitle("feedback_images_label", required: false)
                Spacer()
                Text(String(format: NSLocalizedString("feedback_image_count_format", comment: ""),
                            state.images.count, FeedbackPolicy.maxImageCount))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(state.images) { image in
                    imageTile(image)
                }
                if state.remainingImageSlots > 0 {
                    pickerTile
                }
            }
        }
        .appCardStyle()
    }

    private func imageTile(_ image: FeedbackFormImage) -> some View {
        ZStack {
            Button(action: { previewImage = image }) {
                Group {
                    if let uiImage = UIImage(data: image.data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                    } else {
                        AppIcon(systemName: "photo", size: 20, tint: AppTheme.colors.textTertiary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .background(AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                        .strokeBorder(image.state.failure != nil ? AppTheme.colors.danger : AppTheme.colors.border,
                                      lineWidth: AppTheme.layout.borderWidth)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state.isSubmitting)

            if image.state.isUploading || image.state == .pending {
                AppTheme.colors.overlay
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
            }

            if image.state.failure != nil {
                VStack {
                    Spacer()
                    HStack(spacing: 4) {
                        AppIcon(systemName: "exclamationmark.triangle.fill", size: 12, tint: AppTheme.colors.danger)
                        Button(action: { intent.onRetryImage(id: image.id) }) {
                            Text(LocalizedStringKey("feedback_image_retry"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(AppTheme.colors.brand)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(AppTheme.colors.maskOpaque)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(4)
                }
            }

            VStack {
                HStack {
                    Spacer()
                    Button(action: { intent.onRemoveImage(id: image.id) }) {
                        AppIcon(systemName: "xmark", size: 10, tint: AppTheme.colors.textPrimary)
                            .frame(width: 22, height: 22)
                            .background(AppTheme.colors.maskOpaque)
                            .clipShape(Circle())
                            .overlay(
                                Circle().strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                            )
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isSubmitting)
                    .accessibilityLabel(Text(LocalizedStringKey("feedback_image_remove")))
                }
                Spacer()
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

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
                            Text(LocalizedStringKey("feedback_image_add"))
                                .font(.system(size: 10))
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
        .disabled(isLoadingPickedImages || state.isSubmitting)
        .accessibilityLabel(Text(LocalizedStringKey("feedback_image_add")))
        .onChange(of: pickerItems) { items in
            guard !items.isEmpty else { return }
            pickerItems = []
            loadPickedImages(items)
        }
    }

    private var submitBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppTheme.colors.border)
                .frame(height: 1)
            FeedbackPrimaryButton(titleKey: state.isSubmitting ? "feedback_submitting" : "feedback_submit",
                                  isEnabled: state.canSubmit,
                                  isLoading: state.isSubmitting) {
                submitTapped()
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 10)
        }
        .background(AppTheme.colors.surface1)
    }

    private func submitTapped() {
        guard !state.isSubmitting else { return }
        if !login.isLoggedIn {
            login.onLoginCancelled = {
                loginHintMessage = NSLocalizedString("feedback_login_cancelled_hint", comment: "")
            }
            login.requireLogin {
                intent.onSubmit()
            }
        } else {
            intent.onSubmit()
        }
    }

    // MARK: - 成功态

    private func successContent(feedbackNo: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            VStack(spacing: 14) {
                AppIcon(systemName: "checkmark.circle.fill", size: 52, tint: AppTheme.colors.electric)
                Text(LocalizedStringKey("feedback_submit_success_title"))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                Text(String(format: NSLocalizedString("feedback_submit_success_message_format", comment: ""),
                            feedbackNo))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                FeedbackPrimaryButton(titleKey: "feedback_view_detail", isEnabled: true) {
                    intent.onSuccessViewDetail()
                }
                Button(action: { intent.onSuccessBack() }) {
                    Text(LocalizedStringKey("feedback_back"))
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppTheme.layout.minTouchTarget)
                        .background(AppTheme.colors.surface2)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                        )
                }
                .buttonStyle(.plain)
            }
            .appCardStyle()
            .padding(.horizontal, AppTheme.layout.margin)
            Spacer()
        }
    }

    // MARK: - 辅助

    private func fieldTitle(_ key: String, required: Bool) -> some View {
        HStack(spacing: 4) {
            Text(LocalizedStringKey(key))
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            if required {
                Text("*")
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.danger)
            }
        }
    }

    private func loadPickedImages(_ items: [PhotosPickerItem]) {
        isLoadingPickedImages = true
        Task {
            var payloads: [FeedbackImagePayload] = []
            var rejection: FeedbackImageRejection?
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    if rejection == nil { rejection = .unsupportedType }
                    continue
                }
                let contentType = item.supportedContentTypes.first?.preferredMIMEType
                let filename = item.supportedContentTypes.first?.preferredFilenameExtension
                switch FeedbackImageProcessor.prepare(data: data, contentType: contentType, filename: filename) {
                case let .success(payload):
                    payloads.append(payload)
                case let .failure(reason):
                    if rejection == nil { rejection = reason }
                }
            }
            await MainActor.run {
                isLoadingPickedImages = false
                intent.onAddImages(payloads)
                if let rejection = rejection {
                    intent.reportImageRejection(rejection)
                }
            }
        }
    }
}

#if DEBUG
struct FeedbackFormView_Previews: PreviewProvider {
    static var previews: some View {
        FeedbackFormView.build()
    }
}
#endif
