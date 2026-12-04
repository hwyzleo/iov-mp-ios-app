//
//  ThemeSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-019 on 2026/12/04.
//

import XCTest
@testable import iov

/// TC-019-2 / TC-019-5 / TC-019-6 / TC-019-7：源码级反证——无第二套主题、
/// 无硬编码色值与圆角、无浅色硬编码背景、无随意胶囊、图标统一出口。
final class ThemeSourceScanTests: XCTestCase {

    /// `#filePath` = <repo>/iov/iovTests/Unit/*.swift，三级上跳后为含 `iov.xcodeproj` 的工程目录
    private var projectRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Unit
            .deletingLastPathComponent() // iovTests
            .deletingLastPathComponent() // <repo>/iov
    }

    private var appSourceRoot: URL { projectRoot.appendingPathComponent("iov") }

    /// 允许写字面量色值的唯一位置
    private var themeDefinitionPath: String { "Theme/Theme.swift" }
    /// 允许使用 `Capsule()` 的唯一组件
    private let capsuleAllowList = ["Component/View/AppProgressBar.swift",
                                   "Component/View/AppIndicatorBar.swift"]
    /// 允许把 SF Symbol 当图片拉伸（`.resizable()`）的装饰性图标
    private let resizableImageAllowList = ["Component/View/RefreshScrollView.swift",
                                          "Module/Login/Page/LoginPage_MobileLogin.swift",
                                          "Module/Marketing/Page/VehicleModelConfigPage_FeatureConfig.swift",
                                          "Module/Marketing/Page/VehicleOrderDetailPage_Order.swift",
                                          "Module/Marketing/Page/VehicleOrderDetailPage_Wishlist.swift"]

    // MARK: - TC-019-1 单一主题

    func testExploreThemeIsRemoved() {
        let offenders = swiftSources(under: appSourceRoot).filter { $0.value.contains("ExploreTheme") }
        XCTAssertTrue(offenders.isEmpty, "第二套主题 token 源仍未移除: \(offenders.keys.sorted())")
    }

    func testLegacyThemeTokenNamesAreGone() {
        let legacy = ["cardBackground", "brandMain", "fontPrimary", "fontSecondary", "fontTertiary",
                      "radiusLarge", "radiusMedium", "radiusSmall"]
        let sources = swiftSources(under: appSourceRoot)
        for token in legacy {
            let offenders = sources.filter { $0.value.contains("AppTheme.colors." + token) || $0.value.contains("AppTheme.layout." + token) }
            XCTAssertTrue(offenders.isEmpty, "旧 token 仍在使用: \(token) @ \(offenders.keys.sorted())")
        }
    }

    // MARK: - TC-019-5 无硬编码色值与浅色背景

    func testHexColorsOnlyLiveInThemeDefinition() {
        let sources = swiftSources(under: appSourceRoot)
        for (path, content) in sources where !path.hasSuffix(themeDefinitionPath) {
            XCTAssertFalse(content.contains("Color(hex:"), "主题外写死色值: \(path)")
        }
        XCTAssertTrue(read(appSourceRoot.appendingPathComponent(themeDefinitionPath))?.contains("Color(hex:") ?? false,
                      "Theme.swift 必须是唯一的色值出口")
    }

    func testLightHardcodedBackgroundsAreGone() {
        let lightHex = ["0xf8f8f8", "0xf5f7f6", "0xf2eded", "0xf2eceb", "0xCCCCCC", "0xcccccc"]
        for (path, content) in swiftSources(under: appSourceRoot) {
            for hex in lightHex {
                XCTAssertFalse(content.contains(hex), "浅色硬编码背景: \(hex) @ \(path)")
            }
            if content.contains("background(Color.white)") {
                XCTAssertTrue(path.contains("MyAccountQrcodeView"),
                              "白色背景必须走 surfaceLight，仅二维码画布豁免: \(path)")
            }
        }
    }

    func testWhiteCardsUseSurfaceTokens() {
        // “我的”模块历史白卡片必须已落到表面阶梯
        let pages = ["Module/My/Sub/Invite/View/MyInviteView.swift",
                     "Module/My/Sub/Points/View/MyPointsView.swift",
                     "Module/My/Sub/Article/View/MyArticleView.swift",
                     "Module/My/Sub/Message/View/MyMessageView_List.swift",
                     "Module/My/Sub/ChargingPile/View/ChargingPileView.swift"]
        for page in pages {
            guard let content = read(appSourceRoot.appendingPathComponent(page)) else {
                return XCTFail("\(page) not found")
            }
            XCTAssertTrue(content.contains("AppTheme.colors.surface2"), "\(page) 未使用表面阶梯 token")
        }
    }

    // MARK: - TC-019-3 圆角与硬朗档

    func testNoHardcodedCornerRadiusOutsideTheme() {
        let patterns = [#"cornerRadius\(\s*[0-9]"#, #"cornerRadius:\s*[0-9]"#]
        for (path, content) in swiftSources(under: appSourceRoot) where !path.hasSuffix(themeDefinitionPath) {
            for pattern in patterns {
                let regex = try! NSRegularExpression(pattern: pattern)
                let range = NSRange(content.startIndex..<content.endIndex, in: content)
                let matches = regex.matches(in: content, range: range)
                for match in matches {
                    let snippet = (content as NSString).substring(with: match.range)
                    // `cornerRadius: 0` 表示显式不切圆角，属允许的语义
                    if snippet.contains(": 0") || snippet.contains("(0") { continue }
                    XCTFail("规范外硬编码圆角: \(snippet) @ \(path)")
                }
            }
        }
    }

    func testVehicleControlKeysAreRoundedAndPanelized() {
        guard let panel = read(appSourceRoot.appendingPathComponent("Module/Vehicle/Page/VehicleControlPanel.swift")) else {
            return XCTFail("VehicleControlPanel.swift not found")
        }
        // 2026-12-04 用户口径：车控键回归全局圆角档，不使用硬朗切角与硬描边
        XCTAssertTrue(panel.contains("RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard"),
                      "车控动作键必须与全局圆角档一致")
        XCTAssertFalse(panel.contains("ChamferedRect"), "车控动作键不再使用切角造型")
        XCTAssertFalse(panel.contains("strokeBorder"), "车控动作键不使用硬描边，靠材质与投影分层")
        // 材质：柔和渐变 + 顶部内高光 + 主行动品牌淡染
        XCTAssertTrue(panel.contains("AppTheme.surfaces.key"))
        XCTAssertTrue(panel.contains("AppTheme.surfaces.keySheen"))
        XCTAssertTrue(panel.contains("AppTheme.surfaces.keyPrimary"))
        // 图标仍走车控越野档（2.5px / 方角底托）
        XCTAssertTrue(panel.contains("tier: .vehicle"), "车控图标必须走车控越野档")
        // 面板化：三键同处一块一级容器
        XCTAssertTrue(panel.contains("appCardStyle(radius: AppTheme.layout.radiusPanel)"),
                      "车控面板必须是一级容器内的分组")
        XCTAssertFalse(panel.contains("Circle()"), "车控动作键不得使用圆形造型")
    }

    // MARK: - TC-019-6 无随意胶囊

    func testCapsuleOnlyLivesInApprovedComponents() {
        for (path, content) in swiftSources(under: appSourceRoot) {
            guard content.contains("Capsule()") || content.contains("Capsule(style:") else { continue }
            let allowed = capsuleAllowList.contains { path.contains($0) }
            XCTAssertTrue(allowed, "随意 Capsule() 仍未收敛到组件: \(path)")
        }
    }

    // MARK: - TC-019-4 图标统一出口

    func testSystemIconsGoThroughAppIcon() {
        for (path, content) in swiftSources(under: appSourceRoot) {
            let lines = content.components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("Image(systemName:") {
                if path.hasSuffix("Theme/AppIcon.swift") { continue }
                if line.contains("UIImage(systemName:") { continue }
                let window = lines[index..<min(index + 3, lines.count)].joined(separator: "\n")
                let isResizable = window.contains(".resizable()")
                if isResizable {
                    XCTAssertTrue(resizableImageAllowList.contains { path.contains($0) },
                                  "图片式图标未登记: \(path)")
                    continue
                }
                XCTFail("图标必须经 AppIcon: \(path):\(index + 1) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }

    // MARK: - TC-019-2 一级容器的 1px 光泽边框

    func testCardStyleCarriesGlossBorder() {
        guard let extensionSource = read(appSourceRoot.appendingPathComponent("Theme/Extension.swift")) else {
            return XCTFail("Extension.swift not found")
        }
        XCTAssertTrue(extensionSource.contains("strokeBorder(AppTheme.colors.border"),
                      "appCardStyle 必须叠加 1px 极轻描边")
        XCTAssertTrue(extensionSource.contains("AppTheme.surfaces.card"),
                      "appCardStyle 必须使用一级容器材质渐变")
    }

    // MARK: - TC-019-7 本地化与主题并存

    func testLocalizationKeysStayInSync() {
        let zh = localizationKeys(projectRoot.appendingPathComponent("zh-Hans.lproj/Localizable.strings"))
        let en = localizationKeys(projectRoot.appendingPathComponent("en.lproj/Localizable.strings"))
        XCTAssertFalse(zh.isEmpty)
        XCTAssertEqual(zh, en, "zh-Hans / en key sets must stay identical")
    }

    // MARK: - 工具

    private func swiftSources(under root: URL) -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(at: root,
                                                             includingPropertiesForKeys: nil) else {
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            if let content = read(url) {
                result[url.path] = content
            }
        }
        return result
    }

    private func read(_ url: URL) -> String? {
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func localizationKeys(_ url: URL) -> Set<String> {
        guard let content = read(url) else { return [] }
        var keys: Set<String> = []
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            keys.insert(String(parts[1]))
        }
        return keys
    }
}
