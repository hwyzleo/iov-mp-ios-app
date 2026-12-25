//
//  Extension.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import SwiftUI

// MARK: - 通用 UI 修饰符
extension View {
    /// 一级容器样式：上亮下暗材质 + 1px 受光边缘 + 圆角档 + 内边距（默认统一档）+ 柔和投影
    func appCardStyle(radius: CGFloat = AppTheme.layout.radiusCard,
                      padding: CGFloat = AppTheme.layout.cardPadding) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.padding(padding)
            .background(AppTheme.surfaces.card)
            .clipShape(shape)
            .overlay(shape.strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth))
            .shadow(color: AppTheme.colors.shadow, radius: 16, y: 8)
    }

    /// 一级容器（无内边距）：用于左侧/顶部图片贴边的内容卡，图片可直接贴到卡片边缘
    func appBleedCardStyle(radius: CGFloat = AppTheme.layout.radiusCard) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(AppTheme.surfaces.card)
            .clipShape(shape)
            .overlay(shape.strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth))
            .shadow(color: AppTheme.colors.shadow, radius: 16, y: 8)
    }

    /// 占位符修饰符
    func placeholder<Content: View>(
        when shouldShow: Bool,
        alignment: Alignment = .leading,
        @ViewBuilder placeholder: () -> Content) -> some View {
        ZStack(alignment: alignment) {
            placeholder().opacity(shouldShow ? 1 : 0)
            self
        }
    }

    /// 全屏应用深青黑底色
    func appBackground() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.colors.background)
            .ignoresSafeArea()
    }
    
    /// 为视图指定特定位置的圆角
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

// MARK: - 辅助形状
struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}

// MARK: - 导航控制器扩展 (保持原有侧滑返回)
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return viewControllers.count > 1
    }
}
