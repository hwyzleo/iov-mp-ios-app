//
//  Shapes.swift
//  iov
//
//  硬朗档形状（IOS-APP-DSN-CR-019）
//  车控 / 越野结构件使用切角（chamfer）造型，与圆角档形成「软硬对比」。
//  切角与小圆角二选一使用，不得叠加。
//

import SwiftUI

/// 切角位置
struct ChamferCorner: OptionSet, Hashable {
    let rawValue: Int

    static let topLeading = ChamferCorner(rawValue: 1 << 0)
    static let topTrailing = ChamferCorner(rawValue: 1 << 1)
    static let bottomLeading = ChamferCorner(rawValue: 1 << 2)
    static let bottomTrailing = ChamferCorner(rawValue: 1 << 3)

    static let all: ChamferCorner = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
}

/// 切角矩形：硬朗档动作键 / 结构件造型
struct ChamferedRect: InsettableShape {
    /// nil 时取硬朗档车控切角
    var chamfer: CGFloat?
    var corners: ChamferCorner = .all
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let limit = min(rect.width, rect.height) / 2
        let cut = max(0, min(chamfer ?? AppTheme.layout.chamferControl, limit))

        var path = Path()
        let topLeft = CGPoint(x: rect.minX, y: rect.minY)
        let topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)

        // 左上
        if corners.contains(.topLeading) {
            path.move(to: CGPoint(x: topLeft.x + cut, y: topLeft.y))
        } else {
            path.move(to: topLeft)
        }

        // 上边 → 右上
        if corners.contains(.topTrailing) {
            path.addLine(to: CGPoint(x: topRight.x - cut, y: topRight.y))
            path.addLine(to: topRight)
        } else {
            path.addLine(to: topRight)
        }

        // 右边 → 右下
        if corners.contains(.bottomTrailing) {
            path.addLine(to: CGPoint(x: bottomRight.x, y: bottomRight.y - cut))
            path.addLine(to: bottomRight)
        } else {
            path.addLine(to: bottomRight)
        }

        // 下边 → 左下
        if corners.contains(.bottomLeading) {
            path.addLine(to: CGPoint(x: bottomLeft.x + cut, y: bottomLeft.y))
            path.addLine(to: bottomLeft)
        } else {
            path.addLine(to: bottomLeft)
        }

        // 左边 → 左上
        if corners.contains(.topLeading) {
            path.addLine(to: CGPoint(x: topLeft.x, y: topLeft.y + cut))
        }
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> ChamferedRect {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// 通用容器形状：圆角档或硬朗切角档（二选一，不叠加）
struct AppContainerShape: InsettableShape {
    enum Style: Equatable {
        case rounded(CGFloat)
        case chamfered(CGFloat)
    }

    var style: Style
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let target = rect.insetBy(dx: insetAmount, dy: insetAmount)
        switch style {
        case .rounded(let radius):
            return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: target)
        case .chamfered(let chamfer):
            return ChamferedRect(chamfer: chamfer).path(in: target)
        }
    }

    func inset(by amount: CGFloat) -> AppContainerShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}
