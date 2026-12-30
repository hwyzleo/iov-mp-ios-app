//
//  VehicleHeroCar3D.swift
//  iov
//
//  爱车页 3D 车体查看渲染（IOS-APP-DSN-CR-037 §45.6）
//  复用/改造既有 SceneKit 车模渲染：本地 usdz 文件加载、棚拍式布光 + IBL 环境反射、
//  车底柔边阴影、包围盒自动取景；仅横向拖动旋转（固定轻微俯仰 + LookAt 万向锁锁定世界向上）。
//

import SwiftUI
import SceneKit
import UIKit
import simd

struct VehicleHeroCar3D: UIViewRepresentable {

    /// 本地 usdz 文件地址（由 VehicleBodyModel3dService 下载/缓存得到，不直接使用远程过期下载地址）
    let url: URL
    /// 场景加载完成并挂到 SCNView 后的回调（用于隐藏外层加载态）
    var onReady: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        // 只创建轻量 SCNView；首次解析 / 贴图生成 / 场景搭建放到后台队列异步完成，
        // 避免在 fullScreenCover 上滑动画期间阻塞主线程造成卡顿。
        let scnView = SCNView()
        scnView.backgroundColor = .clear
        scnView.isOpaque = false
        scnView.antialiasingMode = .multisampling4X
        scnView.autoenablesDefaultLighting = false

        // 内存场景模板已命中（同一 App 进程内再次打开）：直接克隆组装（毫秒级），
        // 无需重新解析 usdz，也不再显示 loading。
        if Self.hasCachedModel(for: url) {
            let scene = Self.makeScene(url: url)
            scnView.scene = scene
            context.coordinator.setup(scnView: scnView, scene: scene)
            if let onReady {
                DispatchQueue.main.async { onReady() }
            }
        } else {
            context.coordinator.loadScene(for: url, into: scnView, onReady: onReady)
        }
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    // MARK: - 场景构建

    fileprivate static func makeScene(url: URL) -> SCNScene {
        let scene: SCNScene
        if let template = SceneTemplateCache.template(for: url) {
            // 复用已解析并归一化的模型模板（克隆节点复用几何 / 材质，避免每次重读 usdz）
            scene = SCNScene()
            scene.rootNode.addChildNode(template.clone())
        } else if let loaded = try? SCNScene(url: url, options: nil) {
            applyUpAxisNormalizationIfNeeded(to: loaded)
            SceneTemplateCache.store(loaded.rootNode.clone(), for: url)
            scene = loaded
        } else {
            scene = SCNScene()
        }

        scene.background.contents = UIColor.clear
        addLights(to: scene)
        return scene
    }

    /// 该 usdz 是否已在内存中缓存场景模板（重复打开可跳过 usdz 解析与 loading）
    static func hasCachedModel(for url: URL) -> Bool {
        return SceneTemplateCache.hasTemplate(for: url)
    }

    /// 内存场景模板缓存：按本地 usdz 路径缓存「已解析 + 已做 up 轴归一化」的模型节点。
    /// 文件缓存（磁盘 usdz）解决网络重复下载；本缓存解决 SceneKit 每次重读 usdz 的耗时（~数百 ms）。
    private enum SceneTemplateCache {
        private static let lock = NSLock()
        private static var templates: [String: SCNNode] = [:]
        /// 只保留最近少量模型，避免多车型切换后内存无限增长
        private static let maxEntries = 2

        private static func key(for url: URL) -> String {
            return url.standardizedFileURL.path
        }

        static func hasTemplate(for url: URL) -> Bool {
            lock.lock(); defer { lock.unlock() }
            return templates[key(for: url)] != nil
        }

        static func template(for url: URL) -> SCNNode? {
            lock.lock(); defer { lock.unlock() }
            return templates[key(for: url)]
        }

        static func store(_ node: SCNNode, for url: URL) {
            lock.lock(); defer { lock.unlock() }
            let key = key(for: url)
            if templates.count >= maxEntries, templates[key] == nil {
                templates.removeAll()
            }
            templates[key] = node
        }
    }

    /// 统一模型朝向为 Y-up（SceneKit 世界向上）：
    /// - MDM 上传的 USDZ 可能声明 `upAxis = "Z"`（Blender 导出，无根节点旋转），
    ///   SceneKit 加载后车辆会「侧躺」（车顶朝屏幕一侧、横向拖动像翻滚）；
    /// - 依据包围盒最矮轴判定当前 up 轴并施加一次性校正旋转，已为 Y-up 的模型原样不动。
    private static func applyUpAxisNormalizationIfNeeded(to scene: SCNScene) {
        let root = scene.rootNode
        let (mn, mx) = root.boundingBox
        let correction = VehicleModel3dOrientation.correctionEuler(
            min: SIMD3<Float>(Float(mn.x), Float(mn.y), Float(mn.z)),
            max: SIMD3<Float>(Float(mx.x), Float(mx.y), Float(mx.z)))
        guard correction.x != 0 || correction.z != 0 else { return }

        // 包一层容器再旋转：保留 root 自身变换语义，且 root.boundingBox 会包含该校正
        let model = SCNNode()
        root.childNodes.forEach { child in
            child.removeFromParentNode()
            model.addChildNode(child)
        }
        root.addChildNode(model)
        model.eulerAngles = SCNVector3(x: correction.x, y: correction.y, z: correction.z)
    }

    /// 棚拍式布光：低环境光保留暗部、主方向光给高光、冷色补光塑形；
    /// 再加 IBL 环境反射，让金属漆面/clearcoat 呈现「黑亮」而非灰。
    private static func addLights(to scene: SCNScene) {
        let ambient = SCNNode()
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.intensity = 80
        ambientLight.color = UIColor(white: 1.0, alpha: 1.0)
        ambient.light = ambientLight
        scene.rootNode.addChildNode(ambient)

        let key = SCNNode()
        let keyLight = SCNLight()
        keyLight.type = .directional
        keyLight.intensity = 1600
        keyLight.color = UIColor(white: 1.0, alpha: 1.0)
        key.light = keyLight
        key.eulerAngles = SCNVector3(x: -Float.pi / 4, y: Float.pi / 4, z: 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        let fillLight = SCNLight()
        fillLight.type = .directional
        fillLight.intensity = 220
        fillLight.color = UIColor(white: 0.82, alpha: 1.0)
        fill.light = fillLight
        fill.eulerAngles = SCNVector3(x: -Float.pi / 5, y: -Float.pi / 2.5, z: 0)
        scene.rootNode.addChildNode(fill)

        scene.lightingEnvironment.contents = studioEnvironmentImage
        scene.lightingEnvironment.intensity = 0.95
    }

    /// 生成棚拍环境贴图（等距柱状）：更暗的底 + 顶部/两侧软光箱亮带，
    /// 让黑漆反射出高光条、整体保持黑亮。
    private static func makeStudioEnvironment(size: CGSize = CGSize(width: 1024, height: 512)) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext

            let colors = [
                UIColor(white: 0.14, alpha: 1).cgColor,
                UIColor(white: 0.06, alpha: 1).cgColor,
                UIColor(white: 0.02, alpha: 1).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(),
                                         colors: colors,
                                         locations: [0, 0.55, 1]) {
                cg.drawLinearGradient(gradient,
                                      start: CGPoint(x: 0, y: 0),
                                      end: CGPoint(x: 0, y: size.height),
                                      options: [])
            }

            // 顶部大软光箱
            cg.setFillColor(UIColor(white: 0.9, alpha: 1).cgColor)
            cg.fill(CGRect(x: size.width * 0.32, y: size.height * 0.03,
                           width: size.width * 0.36, height: size.height * 0.08))
            // 左右两侧长条软光箱（车身侧面反射高光）
            cg.setFillColor(UIColor(white: 0.6, alpha: 1).cgColor)
            cg.fill(CGRect(x: size.width * 0.06, y: size.height * 0.28,
                           width: size.width * 0.09, height: size.height * 0.34))
            cg.fill(CGRect(x: size.width * 0.85, y: size.height * 0.28,
                           width: size.width * 0.09, height: size.height * 0.34))
        }
    }

    /// 在车底添加一圈柔和阴影（软椭圆贴片，随相机环绕始终位于车正下方）
    private static func addShadow(to scene: SCNScene, min bmin: SCNVector3, max bmax: SCNVector3) {
        let centerX = (bmin.x + bmax.x) / 2
        let centerZ = (bmin.z + bmax.z) / 2
        let length = bmax.x - bmin.x
        let width = bmax.z - bmin.z

        let plane = SCNPlane(width: CGFloat(length * 0.95), height: CGFloat(width * 0.95))
        let material = SCNMaterial()
        material.diffuse.contents = shadowTextureImage
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.blendMode = .alpha
        plane.materials = [material]

        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.position = SCNVector3(centerX, bmin.y - 0.05, centerZ)
        scene.rootNode.addChildNode(node)
    }

    /// 生成柔边阴影贴图（中心暗、边缘透明的径向渐变）
    private static func makeShadowTexture(size: CGSize = CGSize(width: 256, height: 256)) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2
            let colors = [
                UIColor(white: 0, alpha: 0.72).cgColor,
                UIColor(white: 0, alpha: 0.5).cgColor,
                UIColor(white: 0, alpha: 0).cgColor
            ] as CFArray
            let locations: [CGFloat] = [0, 0.7, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors,
                                         locations: locations) {
                cg.drawRadialGradient(gradient,
                                      startCenter: center, startRadius: 0,
                                      endCenter: center, endRadius: radius,
                                      options: [])
            }
        }
    }

    /// 3D 查看页水平视场角（竖直高度自适应，竖屏不会裁切车体）
    private static let cameraFieldOfView: CGFloat = 40
    /// 棚拍环境贴图 / 阴影贴图只生成一次（后续打开 3D 页复用，避免重复主线程/后台绘制）
    private static let studioEnvironmentImage: UIImage = makeStudioEnvironment()
    private static let shadowTextureImage: UIImage = makeShadowTexture()

    // MARK: - 交互协调器（横向旋转，固定俯仰）

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var cameraNode: SCNNode?
        private var center = simd_float3(0, 0, 0)
        private var elevation: Float = 0.09   // 固定俯仰角（约 5.2°，轻微向下倾斜，不看顶/底）
        private var distance: Float = 6.0
        private var azimuth: Float = .pi       // 初始侧面视角：车头朝左
        private var lift: Float = 0.0         // 全屏页居中显示：目标点即包围盒中心
        private var loadToken = UUID()
        private let loadQueue = DispatchQueue(label: "com.hwyz.iov.vehicle-3d-scene", qos: .userInitiated)

        /// 后台加载场景，完成后回主线程挂载并配置相机 / 手势
        func loadScene(for url: URL, into scnView: SCNView, onReady: (() -> Void)?) {
            let token = UUID()
            loadToken = token
            loadQueue.async {
                let scene = VehicleHeroCar3D.makeScene(url: url)
                DispatchQueue.main.async { [weak self, weak scnView] in
                    guard let self, let scnView, self.loadToken == token else { return }
                    scnView.scene = scene
                    self.setup(scnView: scnView, scene: scene)
                    // 挂载完成后淡入，避免首帧生硬跳出
                    scnView.alpha = 0
                    UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                        scnView.alpha = 1
                    }
                    onReady?()
                }
            }
        }

        func setup(scnView: SCNView, scene: SCNScene) {
            let (bmin, bmax) = scene.rootNode.boundingBox
            center = simd_float3((bmin.x + bmax.x) / 2,
                                 (bmin.y + bmax.y) / 2,
                                 (bmin.z + bmax.z) / 2)
            let size = simd_float3(bmax.x - bmin.x, bmax.y - bmin.y, bmax.z - bmin.z)
            let radius = max(size.x, max(size.y, size.z)) * 0.5
            // 以水平视场角按包围球半径计算距离（竖屏下仍保证整车完整入镜，留 15% 边距）
            let halfFov = Float(VehicleHeroCar3D.cameraFieldOfView) * .pi / 360
            distance = max(radius / sin(halfFov) * 1.15, 2.6)

            // 车底柔边阴影
            VehicleHeroCar3D.addShadow(to: scene, min: bmin, max: bmax)

            // 目标节点：看向车辆中心下方一点，使车体在画面中上移
            let target = SCNNode()
            target.position = SCNVector3(center.x, center.y - lift, center.z)
            scene.rootNode.addChildNode(target)

            let camera = SCNCamera()
            camera.fieldOfView = cameraFieldOfView
            // 水平视场角固定，不受竖屏 / 横屏宽高比影响（避免竖屏时车体横向裁切、显得过大）
            camera.projectionDirection = .horizontal
            camera.zNear = 0.1
            camera.zFar = 500
            camera.wantsHDR = true
            // 关闭自动曝光，避免暗色车模随时间被自动提亮变灰
            camera.wantsExposureAdaptation = false

            let node = SCNNode()
            node.camera = camera
            scene.rootNode.addChildNode(node)

            // 用 LookAt 约束 + 万向锁锁定「世界向上」，保证横向环绕时相机不翻滚
            let lookAt = SCNLookAtConstraint(target: target)
            lookAt.isGimbalLockEnabled = true
            lookAt.worldUp = SCNVector3(0, 1, 0)
            node.constraints = [lookAt]

            cameraNode = node
            scnView.pointOfView = node

            updateCamera()

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.minimumNumberOfTouches = 1
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            pan.cancelsTouchesInView = true
            scnView.isUserInteractionEnabled = true
            scnView.addGestureRecognizer(pan)
        }

        private func updateCamera() {
            guard let cameraNode else { return }
            let cosE = cos(elevation)
            let dir = simd_float3(cosE * sin(azimuth), sin(elevation), cosE * cos(azimuth))
            let pos = center + dir * distance
            cameraNode.position = SCNVector3(pos.x, pos.y, pos.z)
            // 朝向由 SCNLookAtConstraint 维护，这里只改位置
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            switch gesture.state {
            case .began:
                // 起手时清掉系统阈值造成的初始位移，避免方向与幅度突变
                gesture.setTranslation(.zero, in: view)
            case .changed, .ended:
                // 只消费横向位移；竖向位移忽略（不参与旋转），斜向拖动也能即时响应
                let dx = Float(gesture.translation(in: view).x)
                gesture.setTranslation(.zero, in: view)
                guard abs(dx) > 0.01 else { return }
                azimuth -= dx * 0.012
                updateCamera()
            default:
                break
            }
        }

        // 不按方向 / 阈值卡死起手：任意方向都能立即开始手势，竖向位移不产生旋转
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            return true
        }
    }
}

// MARK: - 模型朝向校正（纯函数，便于单测）

/// 车辆 3D 模型 up 轴归一化：SceneKit 相机/环绕以世界 +Y 为向上，
/// 部分 USDZ（如 Blender `upAxis="Z"` 导出、无根节点 -90°X 旋转）需要按包围盒校正。
enum VehicleModel3dOrientation {

    /// 依据包围盒返回所需的校正欧拉角（弧度）；已为 Y-up 返回 zero。
    /// 判据：车辆高度为包围盒最矮维度——最矮轴为 Y 则已正确；
    /// 最矮轴为 Z / X 时分别绕 X / Z 轴旋转 90° 将模型上方映射到世界 +Y。
    static func correctionEuler(min: SIMD3<Float>, max: SIMD3<Float>) -> SIMD3<Float> {
        let sx = abs(max.x - min.x)
        let sy = abs(max.y - min.y)
        let sz = abs(max.z - min.z)
        guard sx > 0, sy > 0, sz > 0 else { return .zero }

        // 已为 Y-up（高度沿 Y）
        if sy <= sx && sy <= sz { return .zero }

        // Z-up（height 沿 Z；如 MDM 上传的 Blender 导出 USDZ）：+Z -> +Y 绕 X -90°
        if sz <= sx && sz <= sy {
            let upIsPositiveZ = (min.z + max.z) >= 0
            return SIMD3<Float>(upIsPositiveZ ? -Float.pi / 2 : Float.pi / 2, 0, 0)
        }

        // X-up（height 沿 X）：+X -> +Y 绕 Z +90°
        if sx <= sy && sx <= sz {
            let upIsPositiveX = (min.x + max.x) >= 0
            return SIMD3<Float>(0, 0, upIsPositiveX ? Float.pi / 2 : -Float.pi / 2)
        }
        return .zero
    }
}
