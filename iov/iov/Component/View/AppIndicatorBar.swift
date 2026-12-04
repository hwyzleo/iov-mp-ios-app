//
//  AppIndicatorBar.swift
//  iov
//
//  轮播 / 频道指示条统一实现（IOS-APP-DSN-CR-019）
//  页面不得直接书写 `Capsule()`；造型与配色经 AppTheme 取 token。
//

import SwiftUI

/// 单段指示条：激活段加宽，未激活段为短点
struct AppIndicatorBar: View {
    var isActive: Bool
    var activeWidth: CGFloat = 16
    var inactiveWidth: CGFloat = 6
    var height: CGFloat = 4
    var activeColor: Color?
    var inactiveColor: Color?
    /// 激活段微光勾边
    var glowing: Bool = false

    var body: some View {
        Capsule(style: .continuous)
            .fill(isActive ? (activeColor ?? AppTheme.colors.brand) : (inactiveColor ?? AppTheme.colors.borderStrong))
            .frame(width: isActive ? activeWidth : inactiveWidth, height: height)
            .shadow(color: glowing && isActive ? (activeColor ?? AppTheme.colors.brand).opacity(0.55) : .clear, radius: 4)
    }
}
