//
//  TopicPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - Types

enum TopicPageTypes {
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content(MallTopicDetailViewState)
            case error(MallFailure)
        }
    }
}

protocol TopicPageModelStateProtocol {
    var contentState: TopicPageTypes.Model.ContentState { get }
}

protocol TopicPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateContent(_ detail: MallTopicDetailViewState)
    func displayError(_ failure: MallFailure)
}

protocol TopicPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onRetry()
}

// MARK: - Model

final class TopicPageModel: ObservableObject, TopicPageModelStateProtocol, TopicPageModelActionProtocol {
    @Published private(set) var contentState: TopicPageTypes.Model.ContentState = .loading

    func displayLoading() { contentState = .loading }
    func updateContent(_ detail: MallTopicDetailViewState) { contentState = .content(detail) }
    func displayError(_ failure: MallFailure) { contentState = .error(failure) }
    func displayError(text: String) { contentState = .error(.other(code: "", message: text)) }
}

// MARK: - Intent

final class TopicPageIntent: TopicPageIntentProtocol {
    private weak var model: TopicPageModel?
    private let service: MallServiceProtocol
    private let topicId: String
    private var didLoad = false

    init(topicId: String, model: TopicPageModel, service: MallServiceProtocol = RealMallService()) {
        self.topicId = topicId
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func onRetry() {
        load()
    }

    private func load() {
        model?.displayLoading()
        service.topicDetail(topicId: topicId) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                guard let detail = MallViewStateMapper.topicDetail(dto) else {
                    self.model?.displayError(.contentUnavailable)
                    return
                }
                self.model?.updateContent(detail)
            case let .failure(failure):
                self.model?.displayError(failure)
            }
        }
    }
}

// MARK: - View

struct TopicPage: View {
    @StateObject private var model: TopicPageModel
    private let intent: TopicPageIntentProtocol

    @State private var selectedProductId: String?
    @State private var showProduct = false

    init(topicId: String, service: MallServiceProtocol = RealMallService()) {
        let model = TopicPageModel()
        _model = StateObject(wrappedValue: model)
        intent = TopicPageIntent(topicId: topicId, model: model, service: service)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_topic_detail"))
            switch model.contentState {
            case .loading:
                Spacer()
                MallLoadingView()
                Spacer()
            case let .error(failure):
                Spacer()
                MallErrorStateView(failure: failure) { intent.onRetry() }
                Spacer()
            case let .content(detail):
                content(detail)
            }
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；不隐藏系统导航栏会和它叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .navigationDestination(isPresented: $showProduct) {
            if let productId = selectedProductId {
                ProductPage.build(productId: productId)
            }
        }
    }

    private func content(_ detail: MallTopicDetailViewState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MallCoverImage(url: detail.imageURL, height: 160, cornerRadius: AppTheme.layout.radiusLarge)
                    .padding(.horizontal, AppTheme.layout.margin)

                VStack(alignment: .leading, spacing: 6) {
                    Text(detail.name)
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.fontPrimary)
                    if let summary = detail.summary, !summary.isEmpty {
                        Text(summary)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.fontSecondary)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)

                if detail.products.isEmpty {
                    MallEmptyStateView(textKey: "mall_empty")
                } else {
                    MallProductGrid(products: detail.products, onTap: { id in
                        selectedProductId = id
                        showProduct = true
                    })
                    .padding(.horizontal, AppTheme.layout.margin)
                }
                Spacer().frame(height: 24)
            }
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Build

extension TopicPage {
    static func build(topicId: String) -> some View {
        TopicPage(topicId: topicId)
    }
}
