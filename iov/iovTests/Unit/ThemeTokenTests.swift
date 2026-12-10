//
//  ThemeTokenTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-019 on 2026/12/04.
//

import XCTest
import SwiftUI
@testable import iov

/// TC-019-1 / TC-019-3 / TC-019-4：单一主题 token、圆角节奏与硬朗档、图标两档。
final class ThemeTokenTests: XCTestCase {

    // MARK: - 工具

    private struct RGBA {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        let a: CGFloat
    }

    private func rgba(_ color: Color) -> RGBA {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBA(r: r, g: g, b: b, a: a)
    }

    private func assertHex(_ color: Color,
                           _ hex: UInt32,
                           file: StaticString = #filePath,
                           line: UInt = #line) {
        let value = rgba(color)
        XCTAssertEqual(value.r * 255, CGFloat((hex >> 16) & 0xFF), accuracy: 1, "red", file: file, line: line)
        XCTAssertEqual(value.g * 255, CGFloat((hex >> 8) & 0xFF), accuracy: 1, "green", file: file, line: line)
        XCTAssertEqual(value.b * 255, CGFloat(hex & 0xFF), accuracy: 1, "blue", file: file, line: line)
        XCTAssertEqual(value.a, 1, accuracy: 0.01, "alpha", file: file, line: line)
    }

    // MARK: - TC-019-1 配色 token 与规范一致

    func testSurfaceLadderMatchesSpec() {
        // CR-020：中性石墨阶梯（对齐探索页视觉走查稿）
        assertHex(AppTheme.colors.background, 0x10131A)
        assertHex(AppTheme.colors.surface1, 0x191C22)
        assertHex(AppTheme.colors.surface2, 0x1D2026)
        assertHex(AppTheme.colors.surface3, 0x272A31)
    }

    func testBrandTokensMatchSpec() {
        assertHex(AppTheme.colors.brand, 0x00F0FF)
        assertHex(AppTheme.colors.brandPressed, 0x00D5D8)
        assertHex(AppTheme.colors.onBrand, 0x0B0E14)
    }

    func testTextLadderMatchesSpec() {
        assertHex(AppTheme.colors.textPrimary, 0xFFFFFF)
        assertHex(AppTheme.colors.textSecondary, 0xB0B8C6)
        assertHex(AppTheme.colors.textTertiary, 0x6C768A)
    }

    func testGlossBorderIsOnePixelWhiteAtEightPercent() {
        let border = rgba(AppTheme.colors.border)
        XCTAssertEqual(border.r, 1, accuracy: 0.001)
        XCTAssertEqual(border.g, 1, accuracy: 0.001)
        XCTAssertEqual(border.b, 1, accuracy: 0.001)
        XCTAssertEqual(border.a, 0.08, accuracy: 0.005)
        XCTAssertEqual(AppTheme.layout.borderWidth, 1, accuracy: 0.001)
    }

    func testEnergyAndRemoteSemanticColorsMatchSpec() {
        assertHex(AppTheme.colors.electric, 0x10E599)
        assertHex(AppTheme.colors.fuel, 0x38BDF8)
        assertHex(AppTheme.colors.warning, 0xF59E0B)
        assertHex(AppTheme.colors.warningAlt, 0xFF7849)
        assertHex(AppTheme.colors.danger, 0xEF4444)

        // CR-014 远控语义色：复用同一组色值，页面只取 token
        assertHex(AppTheme.colors.remoteSuccess, 0x10E599)
        assertHex(AppTheme.colors.remoteWarning, 0xF59E0B)
        assertHex(AppTheme.colors.remoteDanger, 0xEF4444)
        assertHex(AppTheme.colors.remoteNeutral, 0xB0B8C6)
        assertHex(AppTheme.colors.remoteMuted, 0x6C768A)
        assertHex(AppTheme.colors.remoteValue, 0xFFFFFF)
    }

    // MARK: - CR-020 表面阶梯去蓝偏

    /// 表面阶梯必须是中性石墨：保留冷色倾向但不允许整屏读作深蓝（蓝偏 R→B ≤ 12）
    func testSurfaceLadderStaysNeutralGraphite() {
        func blueBias(_ color: Color) -> CGFloat {
            let value = rgba(color)
            return value.b * 255 - value.r * 255
        }
        func brightness(_ color: Color) -> CGFloat {
            let value = rgba(color)
            return 0.2126 * value.r + 0.7152 * value.g + 0.0722 * value.b
        }

        let ladder: [(String, Color)] = [
            ("background", AppTheme.colors.background),
            ("surface1", AppTheme.colors.surface1),
            ("surface2", AppTheme.colors.surface2),
            ("surface3", AppTheme.colors.surface3),
            ("surfaceCardTop", AppTheme.colors.surfaceCardTop),
            ("surfaceCardBottom", AppTheme.colors.surfaceCardBottom),
            ("keyTop", AppTheme.colors.keyTop),
            ("keyBottom", AppTheme.colors.keyBottom)
        ]
        for (name, color) in ladder {
            XCTAssertLessThanOrEqual(blueBias(color), 12, "\(name) 蓝偏过大，观感会回到深蓝")
            XCTAssertGreaterThan(blueBias(color), 0, "\(name) 必须保留冷色倾向，不得变成纯灰")
        }

        // 层级必须单调抬升，否则卡片与底色糊在一起
        XCTAssertLessThan(brightness(AppTheme.colors.background), brightness(AppTheme.colors.surface1))
        XCTAssertLessThan(brightness(AppTheme.colors.surface1), brightness(AppTheme.colors.surface2))
        XCTAssertLessThan(brightness(AppTheme.colors.surface2), brightness(AppTheme.colors.surface3))
    }

    func testSurfaceLightTokenExistsOnlyForExplicitLightForms() {
        // 白底豁免必须来自 token（不得散落 Color.white 背景）
        let light = rgba(AppTheme.colors.surfaceLight)
        XCTAssertGreaterThan(light.r, 0.9)
        XCTAssertGreaterThan(light.g, 0.9)
        XCTAssertGreaterThan(light.b, 0.9)
    }

    // MARK: - TC-019-3 圆角节奏与硬朗档

    func testRadiusScaleMatchesSpec() {
        XCTAssertEqual(AppTheme.layout.radiusBadge, 8, accuracy: 0.001)
        XCTAssertEqual(AppTheme.layout.radiusCard, 16, accuracy: 0.001)
        XCTAssertEqual(AppTheme.layout.radiusPanel, 24, accuracy: 0.001)
    }

    /// CR 口径：媒体块（轮播图 / 宫格图 / 卡片封面）圆角与布局尺寸解耦，统一到同一个 token
    func testMediaRadiusIsSharedAcrossLayouts() {
        XCTAssertEqual(AppTheme.layout.radiusMedia, AppTheme.layout.radiusCard, accuracy: 0.001)
        XCTAssertEqual(AppTheme.layout.radiusMedia, 16, accuracy: 0.001)
    }

    func testHardTierRadiusAndChamferScales() {
        XCTAssertTrue((2...4).contains(AppTheme.layout.radiusHardSmall))
        XCTAssertTrue((2...4).contains(AppTheme.layout.radiusHard))
        XCTAssertEqual(AppTheme.layout.chamferSmall, 4, accuracy: 0.001)
        XCTAssertEqual(AppTheme.layout.chamferControl, 6, accuracy: 0.001)
        XCTAssertEqual(AppTheme.layout.chamferPanel, 8, accuracy: 0.001)
    }

    func testTouchTargetAndIconSize() {
        XCTAssertGreaterThanOrEqual(AppTheme.layout.minTouchTarget, 56)
        XCTAssertLessThanOrEqual(AppTheme.layout.minTouchTarget, 64)
        XCTAssertEqual(AppTheme.layout.iconSize, 24, accuracy: 0.001)
    }

    func testChamferedRectCutsCornersWithoutChangingBounds() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
        let shape = ChamferedRect(chamfer: 6)
        let path = shape.path(in: rect)

        XCTAssertEqual(path.boundingRect.minX, rect.minX, accuracy: 0.01)
        XCTAssertEqual(path.boundingRect.minY, rect.minY, accuracy: 0.01)
        XCTAssertEqual(path.boundingRect.maxX, rect.maxX, accuracy: 0.01)
        XCTAssertEqual(path.boundingRect.maxY, rect.maxY, accuracy: 0.01)

        // 左上角被切掉：路径不经过 (0,0)，而是从 (6,0) 起步
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)) == false)
        XCTAssertTrue(path.contains(CGPoint(x: 3, y: 1)) == false)
        XCTAssertTrue(path.contains(CGPoint(x: 10, y: 1)))
    }

    func testChamferIsClampedToHalfOfShortestSide() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 8)
        // 切角超过短边一半时不得产生自交或越界
        let path = ChamferedRect(chamfer: 20).path(in: rect)
        XCTAssertEqual(path.boundingRect.width, 10, accuracy: 0.01)
        XCTAssertEqual(path.boundingRect.height, 8, accuracy: 0.01)
    }

    func testContainerShapeRoundedAndChamferedDifferButShareBounds() {
        let rect = CGRect(x: 0, y: 0, width: 80, height: 80)
        let rounded = AppContainerShape(style: .rounded(AppTheme.layout.radiusCard)).path(in: rect)
        let chamfered = AppContainerShape(style: .chamfered(AppTheme.layout.chamferControl)).path(in: rect)

        XCTAssertEqual(rounded.boundingRect, chamfered.boundingRect)
        XCTAssertTrue(rounded.contains(CGPoint(x: 8, y: 8)))
        XCTAssertFalse(chamfered.contains(CGPoint(x: 1, y: 1)))
    }

    // MARK: - TC-019-4 图标两档

    func testIconTiersUseDifferentStrokeWeightsAndBackings() {
        // 常规 2px ≈ .regular；车控越野 2.5px ≈ .bold
        XCTAssertEqual(AppIconTier.regular.symbolWeight, Font.Weight.regular)
        XCTAssertEqual(AppIconTier.vehicle.symbolWeight, Font.Weight.bold)

        let regular = AppIconTier.regular.backingShape
        let vehicle = AppIconTier.vehicle.backingShape
        XCTAssertNotEqual(regular.style, vehicle.style)
        if case .rounded = regular.style {} else {
            XCTFail("常规图标底托必须走圆角档")
        }
        if case .chamfered = vehicle.style {} else {
            XCTFail("车控越野图标底托必须走硬朗切角档")
        }
    }
}
