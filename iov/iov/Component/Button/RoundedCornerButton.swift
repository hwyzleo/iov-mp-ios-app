//
//  RoundedCornerButton.swift
//  iov
//
//  统一动作按钮（IOS-APP-DSN-CR-019）
//  造型统一为卡片圆角档 16px，禁止任意全圆角药丸按钮；热区不小于 56px。
//

import SwiftUI

struct RoundedCornerButton: View {
    var name: String?
    var nameLocal: LocalizedStringKey?
    var color: Color
    var bgColor: Color
    var borderColor: Color
    var height: CGFloat
    var fontSize: CGFloat
    var action: (() -> Void)?

    init(
        name: String? = nil,
        nameLocal: LocalizedStringKey? = nil,
        color: Color = AppTheme.colors.onBrand,
        bgColor: Color = AppTheme.colors.brand,
        borderColor: Color = .clear,
        height: CGFloat = AppTheme.layout.minTouchTarget,
        fontSize: CGFloat = 16,
        action: (() -> Void)? = nil
    ) {
        self.name = name
        self.nameLocal = nameLocal
        self.color = color
        self.bgColor = bgColor
        self.borderColor = borderColor
        self.height = height
        self.fontSize = fontSize
        self.action = action
    }

    var body: some View {
        Button(action: { action?() }) {
            ZStack {
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .fill(bgColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                            .stroke(borderColor, lineWidth: AppTheme.layout.borderWidth)
                    )

                Group {
                    if let name = name {
                        Text(name)
                    } else if let nameLocal = nameLocal {
                        Text(nameLocal)
                    }
                }
                .font(.system(size: fontSize, weight: .bold))
                .foregroundColor(color)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(height, AppTheme.layout.minTouchTarget))
        .buttonStyle(PlainButtonStyle())
    }
}

#Preview {
    VStack {
        RoundedCornerButton(name: "主按钮")
        RoundedCornerButton(name: "次级动作", bgColor: AppTheme.colors.surface2)
    }
    .padding()
    .background(AppTheme.colors.background)
}
