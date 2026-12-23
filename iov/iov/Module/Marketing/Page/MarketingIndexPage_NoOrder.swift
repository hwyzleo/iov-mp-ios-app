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
        /// 订阅车辆数据变化，判断是否有未下单心愿单（「我的心愿单」入口显隐）
        @ObservedObject private var vehicleManager = VehicleManager.shared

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
            .overlay(alignment: .topTrailing) {
                if vehicleManager.hasWishlist() {
                    Button {
                        intent.onTapWishlist()
                    } label: {
                        HStack(spacing: 6) {
                            AppIcon(systemName: "heart")
                            Text(LocalizedStringKey("my_wishlist"))
                        }
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.brand)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(AppTheme.colors.surface1)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                            .stroke(AppTheme.colors.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, kStatusBarHeight + 8)
                    .padding(.trailing, AppTheme.layout.margin)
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
                    .foregroundColor(selectedIndex == index ? AppTheme.colors.brand : AppTheme.colors.textSecondary)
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
///
/// 性能修复：视频优先播放本地缓存文件（命中即播，无网络等待）；未命中时展示封面并后台
/// 下载缓存，超过 `streamFallbackDelay` 仍未落盘或下载失败时回落直连流播。
/// 这样切换 Tab 回来不再触发重新拉流，只有首次进入才需要等一次下载。
struct SaleModelMediaView: View {
    /// 首次拉取超过该时长仍未落盘，先用远程流播放，避免长时间只有封面
    private static let streamFallbackDelay: TimeInterval = 1.5
    
    let media: SaleModelMedia
    var isActive: Bool = true
    
    /// 当前实际播放地址：本地缓存文件优先，其次回落远程流
    @State private var playbackURL: URL?
    @State private var isVideoReady = false
    @State private var didVideoFail = false
    /// 正在准备的远程地址；下载回调据此丢弃换车型后的过期结果
    @State private var preparingURL: URL?
    
    var body: some View {
        ZStack {
            placeholder
            
            switch media {
            case let .video(_, cover):
                if !didVideoFail {
                    if let playbackURL {
                        LoopingVideoPlayer(
                            url: playbackURL,
                            isActive: isActive,
                            onReady: { isVideoReady = true },
                            onFailure: { didVideoFail = true }
                        )
                        .opacity(isVideoReady ? 1 : 0)
                    }
                    
                    // 视频就绪前展示封面，避免黑屏/空白（D-017-4）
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
        .onAppear { prepareVideo() }
        .onChange(of: media) { _ in
            resetVideoState()
            prepareVideo()
        }
    }
    
    /// 命中缓存直接播放本地文件，否则先放封面并下载缓存
    private func prepareVideo() {
        guard case let .video(remoteURL, _) = media else {
            playbackURL = nil
            preparingURL = nil
            return
        }
        if let cached = VideoCache.shared.cachedFileURL(for: remoteURL) {
            playbackURL = cached
            preparingURL = nil
            return
        }
        playbackURL = nil
        preparingURL = remoteURL
        VideoCache.shared.download(remoteURL) { result in
            guard preparingURL == remoteURL else { return }
            switch result {
            case let .success(localURL):
                // 已经用远程流兜底播放时不打断当前播放，本次仅完成缓存
                if playbackURL == nil {
                    playbackURL = localURL
                }
            case .failure:
                // 缓存不可用（超限/网络异常）时回落直连流播，保证功能可用
                playbackURL = remoteURL
            }
        }
        // 下载偏慢时先用远程流播放，避免首次进入长时间只有一张封面
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.streamFallbackDelay) {
            guard preparingURL == remoteURL, playbackURL == nil else { return }
            playbackURL = remoteURL
        }
    }
    
    /// 占位：沿用主题背景色，不出现黑底/空白（AC-017-5）
    private var placeholder: some View {
        AppTheme.colors.background
    }
    
    private func resetVideoState() {
        isVideoReady = false
        didVideoFail = false
        playbackURL = nil
        preparingURL = nil
    }
}

struct MarketingIndexPage_NoOrder_Previews: PreviewProvider {
    static var previews: some View {
        MarketingIndexPage.NoOrder(container: MarketingIndexPage.buildContainer())
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}