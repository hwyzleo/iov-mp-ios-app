//
//  Theme.swift
//  iov
//
//  单一主题系统（IOS-APP-DSN-CR-019 / IOS-APP-DSN-CR-020）
//  对齐《手机端配色与组件设计规范》修订版：
//  - 中性石墨表面阶梯 #10131A / #191C22 / #1D2026 / #272A31（CR-020 去蓝偏）
//  - 品牌荧光青 #00F0FF（按下 #00D5D8）
//  - 户外强光高对比文字阶梯 #FFFFFF / #B0B8C6 / #6C768A
//  - 1px 光泽边框 rgba(255,255,255,0.08)
//  - 圆角节奏 8 / 16 / 24 与硬朗档（2~4px 小圆角 / 切角）
//  - 能源、工况与远控语义色
//  页面不得写死色值与圆角，一律经 AppTheme 取 token。
//

import SwiftUI

// MARK: - 颜色 token

public protocol AppColorsProtocol {
    // MARK: 表面阶梯（Surface Elevation）
    /// 背景底色：中性石墨黑 #10131A
    var background: Color { get }
    /// 一级容器：主卡片与板块底色 #191C22（带 1px 光泽边框）
    var surface1: Color { get }
    /// 二级容器 / 可点按控件 #1D2026
    var surface2: Color { get }
    /// 按下态 / 更高一级容器 #272A31
    var surface3: Color { get }
    /// 白底豁免：仅二维码画布、富文本 / H5 正文等必须白底渲染的场景
    var surfaceLight: Color { get }

    // MARK: 边框与填充阶梯
    /// 1px 光泽边框 rgba(255,255,255,0.08)
    var border: Color { get }
    /// 次级分隔线 rgba(255,255,255,0.06)
    var borderSubtle: Color { get }
    /// 强调边框（选中 / 聚焦）rgba(255,255,255,0.20)
    var borderStrong: Color { get }
    /// 弱填充（行背景 / 未激活槽）rgba(255,255,255,0.05)
    var fillSubtle: Color { get }
    /// 强填充（选中药丸底 / 进度槽）rgba(255,255,255,0.10)
    var fillEmphasis: Color { get }
    /// 幽灵填充（极弱分层）rgba(255,255,255,0.02)
    var fillGhost: Color { get }

    // MARK: 品牌
    /// 品牌荧光青 #00F0FF
    var brand: Color { get }
    /// 品牌按下态 #00D5D8
    var brandPressed: Color { get }
    /// 品牌色上的文字 / 图标（深色，保证对比度）#0B0E14
    var onBrand: Color { get }

    // MARK: 文字阶梯（Sunlight-Safe Typography）
    /// 核心读数 / 主标题 #FFFFFF
    var textPrimary: Color { get }
    /// 次级参数与标签 #B0B8C6
    var textSecondary: Color { get }
    /// 辅助说明 #6C768A
    var textTertiary: Color { get }

    // MARK: 能源与工况语义色
    /// 纯电 / 充电绿 #10E599
    var electric: Color { get }
    /// 综合 / 燃油蓝 #38BDF8
    var fuel: Color { get }
    /// 告警与占用橙 #F59E0B
    var warning: Color { get }
    /// 告警替代橙 #FF7849
    var warningAlt: Color { get }
    /// 紧急危险红 #EF4444
    var danger: Color { get }

    // MARK: 远控与车况质量语义色（IOS-APP-DSN-CR-014 / SPEC §22）
    /// state = SUCCEEDED / overallQuality = FRESH
    var remoteSuccess: Color { get }
    /// state = PARTIAL / TIMED_OUT / 字段 STALE / overallQuality = PARTIAL
    var remoteWarning: Color { get }
    /// state = FAILED / 字段 INVALID
    var remoteDanger: Color { get }
    /// 中间态（已提交 / 已下发 / 执行中）
    var remoteNeutral: Color { get }
    /// 未知弱化（UNSUPPORTED / UNKNOWN）
    var remoteMuted: Color { get }
    /// 核心读数（字段 VALID）
    var remoteValue: Color { get }

    // MARK: 体积与材质（卡片渐变、内倒角高光、辉光）
    /// 一级容器渐变顶色（略亮，制造上亮下暗的机能质感）
    var surfaceCardTop: Color { get }
    /// 一级容器渐变底色
    var surfaceCardBottom: Color { get }
    /// 硬朗档动作键渐变顶色
    var keyTop: Color { get }
    /// 硬朗档动作键渐变底色
    var keyBottom: Color { get }
    /// 主行动键渐变顶色（深色 + 品牌倾向）
    var keyPrimaryTop: Color { get }
    /// 主行动键渐变底色
    var keyPrimaryBottom: Color { get }
    /// 品牌辉光
    var glowBrand: Color { get }

    // MARK: 车体图舞台（车体图动效背景：流光绸带 / 地面光池 / 地平线）
    /// 绸带主高光（近白冷光）
    var heroRibbonCore: Color { get }
    /// 绸带强调色（品牌青冷光）
    var heroRibbonAccent: Color { get }
    /// 车底地面光池
    var heroGroundGlow: Color { get }

    // MARK: 遮罩与投影（非主题色，随主题统一出口）
    var shadowSoft: Color { get }
    var shadow: Color { get }
    var overlay: Color { get }
    var maskSoft: Color { get }
    var mask: Color { get }
    var maskOpaque: Color { get }
}

// MARK: - 布局与圆角 token

public protocol AppLayoutProtocol {
    /// 页面外边距
    var margin: CGFloat { get }
    /// 组件垂直间距
    var spacing: CGFloat { get }
    /// 页面板块间距（焦点大图 / 功能宫格 / 信息流之间）
    var sectionSpacing: CGFloat { get }
    /// 卡片内部 Padding
    var cardPadding: CGFloat { get }
    /// 紧凑内边距（小标签 / 多图小格）
    var compactPadding: CGFloat { get }
    /// 顶部媒体面板高度
    var heroHeight: CGFloat { get }
    /// 焦点大图高度（探索页首屏焦点卡）
    var heroHeightLarge: CGFloat { get }

    // MARK: 圆角节奏
    /// Badge / 小标签 / 多图小格 8px
    var radiusBadge: CGFloat { get }
    /// 媒体块统一圆角（轮播图 / 宫格图 / 卡片封面共用，不随布局尺寸变化）
    var radiusMedia: CGFloat { get }
    /// 功能按键 / 卡片 16px
    var radiusCard: CGFloat { get }
    /// 顶层面板 24px
    var radiusPanel: CGFloat { get }

    // MARK: 硬朗档（车控与越野结构件）
    /// 结构件小圆角 2px
    var radiusHardSmall: CGFloat { get }
    /// 结构件小圆角 4px（与切角二选一，不叠加）
    var radiusHard: CGFloat { get }

    // MARK: 切角（chamfer）
    /// 小标签切角 4px
    var chamferSmall: CGFloat { get }
    /// 车控 / 越野动作键切角 6px
    var chamferControl: CGFloat { get }
    /// 面板切角 8px
    var chamferPanel: CGFloat { get }

    // MARK: 线与触控
    /// 光泽边框线宽 1px
    var borderWidth: CGFloat { get }
    /// 车控盲操最小触控热区 56px（上限 64px）
    var minTouchTarget: CGFloat { get }
    /// 功能图标标准尺寸 24px
    var iconSize: CGFloat { get }
}

// MARK: - 字体规范协议

public protocol AppFontsProtocol {
    var bigTitle: Font { get }
    var title1: Font { get }
    var body: Font { get }
    var subtext: Font { get }
}

// MARK: - 默认实现

struct AppTheme {
    /// 单一 token 源：不可变、无协议装箱（避免 SwiftUI 渲染期拷贝协议存在体）
    static let colors = DefaultColors()
    static let layout = DefaultLayout()
    static let fonts = DefaultFonts()
}

/// 材质与体积：渐变与描边只在这里定义，页面与组件不得自行拼接
struct AppSurfaceStyles {
    /// 一级容器：上亮下暗
    var card: LinearGradient {
        LinearGradient(colors: [AppTheme.colors.surfaceCardTop, AppTheme.colors.surfaceCardBottom],
                       startPoint: .top, endPoint: .bottom)
    }

    /// 硬朗档动作键（中性）
    var key: LinearGradient {
        LinearGradient(colors: [AppTheme.colors.keyTop, AppTheme.colors.keyBottom],
                       startPoint: .top, endPoint: .bottom)
    }

    /// 主行动键（品牌背光）：深色渐变 + 品牌色图标，避免大面积荧光填充
    var keyPrimary: LinearGradient {
        LinearGradient(colors: [AppTheme.colors.keyPrimaryTop, AppTheme.colors.keyPrimaryBottom],
                       startPoint: .top, endPoint: .bottom)
    }

    /// 顶部内高光：柔和受光面，替代硬描边
    var keySheen: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0)],
                       startPoint: .top,
                       endPoint: .center)
    }

    /// 品牌辉光（仅用于主行动键 / 聚焦态）
    var brandGlow: RadialGradient {
        RadialGradient(colors: [AppTheme.colors.glowBrand, .clear],
                       center: .top, startRadius: 1, endRadius: 90)
    }
}

extension AppTheme {
    static let surfaces = AppSurfaceStyles()
}

struct DefaultColors: AppColorsProtocol {
    // 表面阶梯（中性石墨：R→B 蓝偏 +6~10，避免整屏读作深蓝）
    let background = Color(hex: "#10131A")
    let surface1 = Color(hex: "#191C22")
    let surface2 = Color(hex: "#1D2026")
    let surface3 = Color(hex: "#272A31")
    let surfaceLight = Color(hex: "#F7F9FA")

    // 边框与填充
    let border = Color.white.opacity(0.08)
    let borderSubtle = Color.white.opacity(0.06)
    let borderStrong = Color.white.opacity(0.20)
    let fillSubtle = Color.white.opacity(0.05)
    let fillEmphasis = Color.white.opacity(0.10)
    let fillGhost = Color.white.opacity(0.02)

    // 品牌
    let brand = Color(hex: "#00F0FF")
    let brandPressed = Color(hex: "#00D5D8")
    let onBrand = Color(hex: "#0B0E14")

    // 文字阶梯
    let textPrimary = Color(hex: "#FFFFFF")
    let textSecondary = Color(hex: "#B0B8C6")
    let textTertiary = Color(hex: "#6C768A")

    // 能源与工况
    let electric = Color(hex: "#10E599")
    let fuel = Color(hex: "#38BDF8")
    let warning = Color(hex: "#F59E0B")
    let warningAlt = Color(hex: "#FF7849")
    let danger = Color(hex: "#EF4444")

    // 远控与车况质量
    let remoteSuccess = Color(hex: "#10E599")
    let remoteWarning = Color(hex: "#F59E0B")
    let remoteDanger = Color(hex: "#EF4444")
    let remoteNeutral = Color(hex: "#B0B8C6")
    let remoteMuted = Color(hex: "#6C768A")
    let remoteValue = Color(hex: "#FFFFFF")

    // 体积与材质（中性石墨：上亮下暗 + 边缘高光，避免大面积纯色平面）
    let surfaceCardTop = Color(hex: "#1D2026")
    let surfaceCardBottom = Color(hex: "#191C22")
    let keyTop = Color(hex: "#272A31")
    let keyBottom = Color(hex: "#191C22")
    let keyPrimaryTop = Color(hex: "#123441")
    let keyPrimaryBottom = Color(hex: "#0A1A21")
    let glowBrand = Color(hex: "#00F0FF").opacity(0.24)

    // 车体图舞台（动效背景：冷光绸带 + 地面光池，不参与语义告警色）
    let heroRibbonCore = Color(hex: "#DDF6FF")
    let heroRibbonAccent = Color(hex: "#00F0FF")
    let heroGroundGlow = Color(hex: "#7CC9FF")

    // 遮罩与投影
    let shadowSoft = Color.black.opacity(0.05)
    let shadow = Color.black.opacity(0.20)
    let overlay = Color.black.opacity(0.35)
    let maskSoft = Color.black.opacity(0.45)
    let mask = Color.black.opacity(0.60)
    let maskOpaque = Color.black.opacity(0.75)
}

struct DefaultLayout: AppLayoutProtocol {
    let margin: CGFloat = 16
    let spacing: CGFloat = 16
    let sectionSpacing: CGFloat = 24
    let cardPadding: CGFloat = 16
    let compactPadding: CGFloat = 8
    let heroHeight: CGFloat = 200
    let heroHeightLarge: CGFloat = 220

    let radiusBadge: CGFloat = 8
    /// 媒体块统一圆角：与容器尺寸解耦，轮播 / 宫格 / 卡片封面统一 16，避免「大图圆角大 / 小图圆角小」
    let radiusMedia: CGFloat = 16
    let radiusCard: CGFloat = 16
    let radiusPanel: CGFloat = 24

    let radiusHardSmall: CGFloat = 2
    let radiusHard: CGFloat = 4

    let chamferSmall: CGFloat = 4
    let chamferControl: CGFloat = 6
    let chamferPanel: CGFloat = 8

    let borderWidth: CGFloat = 1
    let minTouchTarget: CGFloat = 56
    let iconSize: CGFloat = 24
}

struct DefaultFonts: AppFontsProtocol {
    let bigTitle = Font.system(size: 24, weight: .bold)
    let title1 = Font.system(size: 18, weight: .bold)
    let body = Font.system(size: 15, weight: .regular)
    let subtext = Font.system(size: 12, weight: .regular)
}

// MARK: - Color 扩展支持 Hex 字符串
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    /// 供测试读取的整数色值（ARGB）
    var themeArgb: UInt32 {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt32(a * 255) << 24)
            | (UInt32(r * 255) << 16)
            | (UInt32(g * 255) << 8)
            | UInt32(b * 255)
    }
}
