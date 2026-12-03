//
//  MarketingIndexPage_NoOrder.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import SwiftUI
import Kingfisher

extension MarketingIndexPage {
    struct NoOrder: View {
        @StateObject var container: MviContainer<MarketingIndexIntentProtocol, MarketingIndexModelStateProtocol>
        private var intent: MarketingIndexIntentProtocol { container.intent }
        private var state: MarketingIndexModelStateProtocol { container.model }
        
        var body: some View {
            ZStack(alignment: .bottom) {
                SaleModelImageSlider(
                    saleModelList: state.saleModelList,
                    selectedIndex: state.selectedSaleModelIndex,
                    onIndexChange: { index in intent.onTapSelectSaleModel(index: index) }
                )
                .edgesIgnoringSafeArea(.all)
                
                VStack(spacing: 0) {
                    if state.saleModelList.count > 1 {
                        SaleModelTabBar(
                            saleModelList: state.saleModelList,
                            selectedIndex: state.selectedSaleModelIndex,
                            onTap: { index in intent.onTapSelectSaleModel(index: index) }
                        )
                        .padding(.top, kStatusBarHeight)
                    }
                    
                    Spacer()
                    
                    RoundedCornerButton(nameLocal: LocalizedStringKey("order_now")) {
                        intent.onTapModelConfig()
                    }
                    .frame(width: 300)
                    .padding(.bottom, 50)
                }
            }
        }
    }
}

struct SaleModelTabBar: View {
    var saleModelList: [SaleModelMp]
    var selectedIndex: Int
    var onTap: (Int) -> Void
    
    var body: some View {
        HStack(spacing: 16) {
            ForEach(0..<saleModelList.count, id: \.self) { index in
                Text(saleModelList[index].modelName)
                    .font(selectedIndex == index ? AppTheme.fonts.title1 : AppTheme.fonts.body)
                    .foregroundColor(selectedIndex == index ? AppTheme.colors.brandMain : AppTheme.colors.fontSecondary)
                    .onTapGesture { onTap(index) }
            }
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 12)
    }
}

struct SaleModelImageSlider: View {
    var saleModelList: [SaleModelMp]
    var selectedIndex: Int
    var onIndexChange: (Int) -> Void
    
    var body: some View {
        TabView(selection: Binding(
            get: { selectedIndex },
            set: { onIndexChange($0) }
        )) {
            ForEach(0..<saleModelList.count, id: \.self) { modelIndex in
                SaleModelMediaView(
                    media: SaleModelMedia.resolve(saleModel: saleModelList[modelIndex]),
                    // 仅当前选中的车型播放视频：TabView 会预构建所有页，
                    // 未选中的页只用封面静态图，避免多路解码与后台播放（D-017-5）。
                    isActive: modelIndex == selectedIndex
                )
                .ignoresSafeArea()
                .tag(modelIndex)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }
}

/// 单个销售车型的媒体渲染：视频 → 图片 → 占位三级降级（IOS-APP-DSN-CR-017 §25.5）
struct SaleModelMediaView: View {
    let media: SaleModelMedia
    var isActive: Bool = true
    
    @State private var isVideoReady = false
    @State private var didVideoFail = false
    
    var body: some View {
        ZStack {
            placeholder
            
            switch media {
            case let .video(url, cover):
                if !didVideoFail {
                    LoopingVideoPlayer(
                        url: url,
                        isActive: isActive,
                        onReady: { isVideoReady = true },
                        onFailure: { didVideoFail = true }
                    )
                    .opacity(isVideoReady ? 1 : 0)
                    
                    // 视频加载完成前展示封面，避免黑屏/空白（D-017-4）
                    if !isVideoReady, let cover {
                        KFImage(cover)
                            .resizable()
                            .scaledToFill()
                    }
                }
            case let .images(urls):
                if let first = urls.first {
                    KFImage(first)
                        .resizable()
                        .scaledToFill()
                }
            case .placeholder:
                EmptyView()
            }
        }
        .clipped()
        .onChange(of: media) { _ in
            resetVideoState()
        }
    }
    
    /// 占位：沿用主题背景色，不出现黑底/空白（AC-017-5）
    private var placeholder: some View {
        AppTheme.colors.background
    }
    
    private func resetVideoState() {
        isVideoReady = false
        didVideoFail = false
    }
}

struct MarketingIndexPage_NoOrder_Previews: PreviewProvider {
    static var previews: some View {
        MarketingIndexPage.NoOrder(container: MarketingIndexPage.buildContainer())
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}