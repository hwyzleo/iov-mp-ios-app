//
//  VehicleHeroStage.swift
//  iov
//
//  车辆页首屏视觉：
//    1) `VehicleAuroraBackdrop` —— 整屏动效背景（流光绸带），不设卡片、不设边框，
//       直接铺在页面上，顶部内容（状态栏 / 顶栏 / 续航读数 / 能源分布 / 车体图）
//       全部浮在它之上；
//    2) `VehicleHeroCar` —— 车体图图层（羽化边缘 + 车底光池 + 地平线冷光），
//       永远画在绸带之上，线从车后穿过，不从车前盖过。
//
//  约束：
//    - 颜色只取 AppTheme token（heroRibbonCore / heroRibbonAccent /
//      heroGroundGlow / heroHorizon），此处不写死色值；
//    - 动效由 TimelineView(.animation) + Canvas 驱动，无 Timer / 无 @State 时基；
//      开启「减弱动态效果」时停帧冻结为静态构图；
//    - 车体图不做色彩篡改（不加 screen 混合），保证车漆观感不失真。
//

import SwiftUI
import Kingfisher

// MARK: - 整屏动效背景

/// 流光绸带背景：铺满整块区域，向下渐隐进页面底色，不裁圆角、不描边
struct VehicleAuroraBackdrop: View {
    /// 背景高度（覆盖顶栏 + 续航读数 + 车体图），超出后完全融入页面底色
    var height: CGFloat = 624
    /// 是否播放流光动画（转场期间可先冻结为静态构图，待转场结束再启动，避免与转场动画争抢帧）
    var isAnimated: Bool = true

    var body: some View {
        ZStack(alignment: .bottom) {
            // 底色：与页面底色同色，与上方顶栏 / 下方页面无接缝
            AppTheme.colors.background

            // 流光绸带（全部在车体图之下）
            VehicleAuroraRibbons(isAnimated: isAnimated)

            // 底部渐隐：绸带溶进页面底色，避免出现「一块背景」的硬边
            LinearGradient(stops: [.init(color: AppTheme.colors.background.opacity(0), location: 0),
                                   .init(color: AppTheme.colors.background.opacity(0), location: 0.42),
                                   .init(color: AppTheme.colors.background.opacity(0.72), location: 0.78),
                                   .init(color: AppTheme.colors.background, location: 1)],
                           startPoint: .top,
                           endPoint: .bottom)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

/// 多条正弦绸带：宽光带模糊打底形成绸缎体积，细亮线压核心形成高光
private struct VehicleAuroraRibbons: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isAnimated: Bool = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !isAnimated)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                // 上下文按背景高度归一化：baseY 是相对背景高度的比例
                for ribbon in VehicleRibbon.specs {
                    let path = VehicleRibbon.path(for: ribbon, size: size, seconds: seconds)
                    // 宽光带：模糊后作为绸带的漫射体
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: 16))
                        layer.stroke(path,
                                     with: VehicleRibbon.shading(for: ribbon,
                                                                 size: size,
                                                                 opacity: ribbon.opacity * 0.58),
                                     lineWidth: ribbon.glowWidth)
                    }
                    // 核心亮线
                    context.stroke(path,
                                   with: VehicleRibbon.shading(for: ribbon,
                                                               size: size,
                                                               opacity: ribbon.opacity),
                                   lineWidth: ribbon.coreWidth)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// 单条绸带的参数与几何
private struct VehicleRibbon {
    var baseY: CGFloat
    var amplitude: CGFloat
    var waves: CGFloat
    var tilt: CGFloat
    var speed: Double
    var phase: Double
    var coreWidth: CGFloat
    var glowWidth: CGFloat
    var color: Color
    var opacity: Double

    /// 五条绸带：不同节奏叠加，避免出现可辨识的周期；
    /// baseY 为相对背景高度的比例，落在首屏上半部到车身一带
    static var specs: [VehicleRibbon] {
        [
            VehicleRibbon(baseY: 0.16, amplitude: 0.030, waves: 1.10, tilt: -0.05,
                          speed: 0.19, phase: 0.0, coreWidth: 1.0, glowWidth: 54,
                          color: AppTheme.colors.heroRibbonCore, opacity: 0.62),
            VehicleRibbon(baseY: 0.26, amplitude: 0.040, waves: 0.85, tilt: 0.06,
                          speed: -0.13, phase: 1.7, coreWidth: 1.0, glowWidth: 46,
                          color: AppTheme.colors.heroRibbonCore, opacity: 0.50),
            VehicleRibbon(baseY: 0.09, amplitude: 0.026, waves: 1.55, tilt: 0.03,
                          speed: 0.27, phase: 3.1, coreWidth: 0.8, glowWidth: 36,
                          color: AppTheme.colors.heroRibbonCore, opacity: 0.40),
            VehicleRibbon(baseY: 0.38, amplitude: 0.046, waves: 0.70, tilt: -0.08,
                          speed: 0.11, phase: 4.4, coreWidth: 1.2, glowWidth: 72,
                          color: AppTheme.colors.heroRibbonAccent, opacity: 0.34),
            VehicleRibbon(baseY: 0.32, amplitude: 0.032, waves: 1.35, tilt: -0.03,
                          speed: -0.21, phase: 5.5, coreWidth: 0.8, glowWidth: 30,
                          color: AppTheme.colors.heroRibbonAccent, opacity: 0.28)
        ]
    }

    /// 采样正弦曲线后用「中点二次贝塞尔」平滑，避免折线感
    static func path(for ribbon: VehicleRibbon, size: CGSize, seconds: Double) -> Path {
        let steps = max(16, Int(size.width / 10))
        let drift = seconds * ribbon.speed + ribbon.phase
        let breathe = CGFloat(sin(seconds * 0.23 + ribbon.phase)) * 0.012

        var points: [CGPoint] = []
        points.reserveCapacity(steps + 1)
        for index in 0...steps {
            let p = CGFloat(index) / CGFloat(steps)
            // 左右各留 12% 余量，绸带从画面外侧进出
            let x = (-0.12 + 1.24 * p) * size.width
            let wave = CGFloat(sin(Double(p) * Double(ribbon.waves) * 2 * Double.pi + drift))
            let y = size.height * (ribbon.baseY
                                   + wave * ribbon.amplitude
                                   + (p - 0.5) * ribbon.tilt
                                   + breathe)
            points.append(CGPoint(x: x, y: y))
        }

        var path = Path()
        path.move(to: points[0])
        for index in 1..<(points.count - 1) {
            let current = points[index]
            let next = points[index + 1]
            let mid = CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2)
            path.addQuadCurve(to: mid, control: current)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }

    /// 沿线渐变：两端淡出，中段最亮
    static func shading(for ribbon: VehicleRibbon, size: CGSize, opacity: Double) -> GraphicsContext.Shading {
        let gradient = Gradient(stops: [
            .init(color: ribbon.color.opacity(0), location: 0),
            .init(color: ribbon.color.opacity(opacity * 0.50), location: 0.22),
            .init(color: ribbon.color.opacity(opacity), location: 0.50),
            .init(color: ribbon.color.opacity(opacity * 0.45), location: 0.78),
            .init(color: ribbon.color.opacity(0), location: 1)
        ])
        return .linearGradient(gradient,
                               startPoint: .zero,
                               endPoint: CGPoint(x: size.width, y: size.height * 0.12))
    }
}

// MARK: - 车体图图层

/// 车体图：无卡片、无边框，直接浮在整屏动效背景之上；
/// 图层顺序保证「绸带在车后」，车前不再叠加流光。
struct VehicleHeroCar: View {
    /// 车体图地址（车体图优先、营销图兜底的优先级由上层决定）
    let url: URL
    /// 换包但 URL 不变时强制重建 KFImage，避免命中旧位图缓存
    var reloadToken: Int = 0
    /// 车体图绘制高度
    var imageHeight: CGFloat = 204
    /// 预览 / 快照渲染用：直接注入图片，绕开网络与缓存
    var previewImage: UIImage? = nil

    /// 素材是否自带 alpha（true → 不加任何遮罩，动效背景完整透出）
    @State private var carImageIsCutout = false

    var body: some View {
        ZStack(alignment: .bottom) {
            // 车底光池：车「站」在地面上
            Ellipse()
                .fill(AppTheme.colors.heroGroundGlow.opacity(0.26))
                .frame(height: 62)
                .padding(.horizontal, 44)
                .blur(radius: 30)
                .offset(y: -22)

            carImage
        }
        // 给车底光池留出下方空间，车体图本身仍按 imageHeight 绘制
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
    }

    // MARK: 车体图

    @ViewBuilder
    private var carImage: some View {
        if carImageIsCutout {
            // 素材自带 alpha（真透明抠图）：直接叠在动效背景上，绸带可完整透出
            carImageContent
        } else {
            // 素材是「不透明整图」：只做四边渐隐，让自带底色向外过渡（不再叠加任何半透明黑色层）
            carImageContent
                .mask(edgeFeather(isVertical: true))
                .mask(edgeFeather(isVertical: false))
        }
    }

    @ViewBuilder
    private var carImageContent: some View {
        Group {
            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFit()
                    .onAppear { refreshCutout(previewImage) }
            } else {
                KFImage(url)
                    .placeholder {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                    }
                    .fade(duration: 0.2)
                    .resizable()
                    // onSuccess 属 KFImage 链式 API，必须排在普通 View 修饰符之前
                    .onSuccess { result in refreshCutout(result.image) }
                    .scaledToFit()
            }
        }
        .frame(height: imageHeight)
        .padding(.horizontal, AppTheme.layout.margin)
        .id("vehicleBody-\(reloadToken)")
    }

    /// 素材替换后重判一次底色形态（换包 / 换配置都会走这里）
    private func refreshCutout(_ image: UIImage) {
        let cutout = VehicleCarCutout.hasTransparentMargin(image)
        if cutout != carImageIsCutout {
            carImageIsCutout = cutout
        }
    }

    /// 边缘羽化遮罩：纵向 28% / 横向 12% 渐隐
    private func edgeFeather(isVertical: Bool) -> LinearGradient {
        let fade: CGFloat = isVertical ? 0.28 : 0.12
        return LinearGradient(stops: [.init(color: .clear, location: 0),
                                      .init(color: .black, location: fade),
                                      .init(color: .black, location: 1 - fade),
                                      .init(color: .clear, location: 1)],
                              startPoint: isVertical ? .top : .leading,
                              endPoint: isVertical ? .bottom : .trailing)
    }
}

// MARK: - 素材透明度判定（纯函数，便于单测）

/// 判断车体图是否自带透明通道（真正的抠图素材）。
/// 自带 alpha 时无需任何遮罩 / 压平，动效背景可以完整透出；
/// 不透明整图则退回「四边渐隐」形态。
enum VehicleCarCutout {
    /// 边缘 alpha 低于该值即认为素材是透明底（留 10% 余量容忍压缩噪点）
    static let transparentThreshold: CGFloat = 0.90

    static func hasTransparentMargin(_ image: UIImage) -> Bool {
        guard let marginAlpha = borderAlpha(image) else { return false }
        return marginAlpha <= transparentThreshold
    }

    /// 缩到 16×16 后采样最外圈的最小 alpha
    static func borderAlpha(_ image: UIImage) -> CGFloat? {
        guard let cgImage = image.cgImage else { return nil }
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        var minimum: CGFloat?
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress,
                                          width: side,
                                          height: side,
                                          bitsPerComponent: 8,
                                          bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            context.interpolationQuality = .low
            // 先铺黑底：不透明素材画上去 alpha 恒为 255，透明素材保留原 alpha
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

            let bytes = buffer.bindMemory(to: UInt8.self)
            var lowest: CGFloat = 1
            for y in 0..<side {
                for x in 0..<side where x == 0 || y == 0 || x == side - 1 || y == side - 1 {
                    let alpha = CGFloat(bytes[(y * side + x) * 4 + 3]) / 255
                    lowest = min(lowest, alpha)
                }
            }
            minimum = lowest
        }
        return minimum
    }
}
