//
//  VehicleModel3dView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  爱车页 3D 车模全屏查看页（IOS-APP-DSN-CR-037 §45.6）
//
//  - fullScreenCover 呈现；含加载 / 可重试错误态与关闭返回；
//  - 背景复用爱车页车体图舞台语言：流光绸带（VehicleAuroraBackdrop）+ 中心柔光 + 车底光池；
//  - loaded 时以本地缓存 usdz 文件地址加载 SceneKit（仅横向拖动旋转、俯仰锁定）；
//  - 不下载远程地址、不伪造车模。
//

import SwiftUI

struct VehicleModel3dView: View {

    let downloadState: BodyModel3dDownloadState
    var onRetry: () -> Void
    var onClose: () -> Void

    /// fullScreenCover 上滑动效结束后再挂载 SceneKit / 启动流光动画，
    /// 避免重型场景构建与转场动画同帧争抢主线程造成「上滑卡一下」。
    @State private var isPresentationSettled = false
    @State private var isSceneRendered = false

    var body: some View {
        ZStack {
            background

            content

            // 顶部标题 / 关闭 + 底部手势提示
            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomHint
            }
        }
        .preferredColorScheme(.dark)
        .task {
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled else { return }
            isPresentationSettled = true
        }
    }

    // MARK: - 背景（类似车体图舞台：流光绸带 + 中心柔光 + 车底光池）

    private var background: some View {
        GeometryReader { proxy in
            ZStack {
                AppTheme.colors.background

                // 流光绸带动效背景（与爱车页车体图同款；转场期间先冻结为静态，结束后再启动）
                VehicleAuroraBackdrop(height: proxy.size.height, isAnimated: isPresentationSettled)

                // 中心品牌柔光，衬托车体轮廓
                RadialGradient(
                    colors: [
                        AppTheme.colors.brand.opacity(0.16),
                        AppTheme.colors.brand.opacity(0.05),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: max(proxy.size.width, proxy.size.height) * 0.58
                )

                // 车底地面光池（与 VehicleHeroCar 车底光池同款）
                Ellipse()
                    .fill(AppTheme.colors.heroGroundGlow.opacity(0.28))
                    .frame(width: proxy.size.width * 0.72,
                           height: min(proxy.size.height * 0.12, 104))
                    .blur(radius: 34)
                    .offset(y: min(proxy.size.height * 0.10, 88))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - 顶部栏

    private var topBar: some View {
        HStack {
            Button(action: onClose) {
                AppIcon(systemName: "xmark", size: 18, tint: AppTheme.colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.colors.surface2)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.vehicle_model_3d_close))
            Spacer()
        }
        .overlay {
            Text(L10n.vehicle_model_3d_title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.top, 8)
    }

    private var bottomHint: some View {
        Text(L10n.vehicle_model_3d_hint)
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.textTertiary)
            .padding(.bottom, 24)
            .allowsHitTesting(false)
    }

    // MARK: - 内容状态

    @ViewBuilder
    private var content: some View {
        switch downloadState {
        case .idle, .loading:
            loadingView
        case let .loaded(fileURL):
            loadedContent(fileURL: fileURL)
        case .error:
            VStack(spacing: 16) {
                AppIcon(systemName: "exclamationmark.triangle", size: 28, tint: AppTheme.colors.warning)
                Text(L10n.vehicle_model_3d_error)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Button(action: onRetry) {
                    Text(L10n.vehicle_model_3d_retry)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.onBrand)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(AppTheme.colors.brand)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 无论首开还是复用内存模板：都等待 fullScreenCover 上滑转场结束后再挂载 SceneKit，
    /// 避免在转场动画期间创建 SCNView / 首帧渲染造成卡顿（优先保证转场顺滑，短暂 loading 可接受）。
    /// 复用模板时挂载本身为毫秒级，loading 仅覆盖转场等待时间。
    private func loadedContent(fileURL: URL) -> some View {
        ZStack {
            if isPresentationSettled {
                VehicleHeroCar3D(url: fileURL, onReady: {
                    isSceneRendered = true
                })
                .id(fileURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel(Text(L10n.vehicle_model_3d_title))
            }
            if !isSceneRendered {
                loadingView
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
            Text(L10n.vehicle_model_3d_loading)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
        }
    }
}
