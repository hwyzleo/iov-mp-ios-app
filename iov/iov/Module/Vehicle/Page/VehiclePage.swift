//
//  VehiclePage.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import UIKit
import Kingfisher

struct VehiclePage: View {

    @StateObject var container: MviContainer<VehicleIntentProtocol, VehicleModelStateProtocol>
    private var intent: VehicleIntentProtocol { container.intent }
    private var state: VehicleModelStateProtocol { container.model }
    /// 订阅车辆数据版本：VSO 返回 VIN 后自动重查人车关系
    @ObservedObject private var vehicleManager = VehicleManager.shared

    @State private var showHowToBind = false
    @State private var scanFailureItem: VehicleBindingFailure?
    @State private var loginHintItem: VehicleBindingLoginHint?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(1.5)
            case .content:
                contentView
            case let .info(text):
                contentView
                InfoTip(text: text)
            case let .error(text):
                contentView
                ErrorTip(text: text)
            }
        }
        .onAppear {
            intent.viewOnAppear()
        }
        .onChange(of: vehicleManager.revision) { _ in
            intent.onVehicleDataChanged()
        }
        .onChange(of: scenePhase) { phase in
            // 仅真正进入后台才停止自动轮询（.inactive 如控制中心/来电不打断恢复）；
            // 回前台不自动重启，仅保留手动刷新。
            intent.onScenePhaseChange(isActive: phase != .background)
        }
        .onChange(of: state.scanFailure) { newValue in
            if let newValue {
                scanFailureItem = newValue
            }
        }
        .onChange(of: state.loginHint) { newValue in
            loginHintItem = newValue
        }
        // 扫码失败：按分类渲染按钮（重试 / 重新扫码 / 需人工 / 去登录）
        .sheet(item: $scanFailureItem, onDismiss: { intent.onDismissScanFailure() }) { failure in
            VehicleBindingScanFailureSheet(
                failure: failure,
                onRetry: {
                    scanFailureItem = nil
                    intent.onTapRetryScan()
                },
                onRescan: {
                    scanFailureItem = nil
                    intent.onTapRescan()
                },
                onLogin: {
                    scanFailureItem = nil
                    intent.onTapScanLogin()
                },
                onDismiss: {
                    scanFailureItem = nil
                    intent.onDismissScanFailure()
                }
            )
        }
        .alert(item: $loginHintItem) { hint in
            Alert(title: Text("vehicle_binding_alert_title"),
                  message: Text(LocalizedStringKey(hint.localizationKey)),
                  dismissButton: .default(Text("vehicle_binding_alert_ok")) {
                      intent.onDismissLoginHint()
                  })
        }
        // 高风险车控二次确认：写明脱敏 VIN 与目标动作，禁止无确认批量操作
        .alert(item: Binding(
            get: { state.pendingRemoteConfirmation },
            set: { value in
                if value == nil { intent.onCancelRemoteControl() }
            }
        )) { confirmation in
            Alert(title: Text(LocalizedStringKey(confirmation.titleKey)),
                  message: Text(LocalizedStringKey(confirmation.messageKey)) + Text(" ") + Text(confirmation.maskedVin),
                  primaryButton: .default(Text("remote_confirm_action")) {
                      intent.onConfirmRemoteControl()
                  },
                  secondaryButton: .cancel(Text("remote_confirm_cancel")) {
                      intent.onCancelRemoteControl()
                  })
        }
        .sheet(isPresented: Binding(
            get: { state.bindingSession != nil },
            set: { presented in
                if !presented { intent.onDismissBindingSheet() }
            }
        )) {
            if let session = state.bindingSession {
                VehicleBindingConfirmSheet(
                    session: session,
                    operationState: state.bindingOperationState,
                    lastFailure: state.lastBindingFailure,
                    pollingExhausted: state.pollingExhausted,
                    onConfirm: { intent.onConfirmBinding() },
                    onRefresh: { intent.onTapRefreshBindingResult() },
                    onCancel: { intent.onDismissBindingSheet() },
                    onRescan: {
                        intent.onDismissBindingSheet()
                        intent.onTapRescan()
                    }
                )
            }
        }
        .sheet(isPresented: $showHowToBind) {
            VehicleHowToBindSheet()
        }
        .fullScreenCover(isPresented: Binding(
            get: { state.showScan },
            set: { state.showScan = $0 }
        )) {
            VehicleBindingScanView(onResult: { intent.onScanResult(payload: $0) })
        }
        .fullScreenCover(isPresented: Binding(
            get: { state.showLogin },
            set: { state.showLogin = $0 }
        )) {
            LoginPage.buildMobileLogin()
        }
        .fullScreenCover(isPresented: Binding(
            get: { state.showBodyModel3d },
            set: { presented in
                if !presented { intent.onDismissBodyModel3d() }
            }
        )) {
            VehicleModel3dView(downloadState: state.bodyModel3dDownloadState,
                               onRetry: { intent.onRetryBodyModel3dDownload() },
                               onClose: { intent.onDismissBodyModel3d() })
        }
    }

    @ViewBuilder
    private var contentView: some View {
        Content(
            intent: intent,
            imageUrl: VehicleManager.shared.getCurrentVehicle()?.imageUrl,
            bodyImageUrl: state.bodyImageUrl,
            bodyImageReloadToken: state.bodyImageReloadToken,
            bodyModel3dAvailability: state.bodyModel3dAvailability,
            displayState: state.displayState,
            maskedVin: state.maskedVin,
            displayName: VehicleManager.shared.getCurrentVehicle()?.displayName,
            actionBusy: state.actionBusy,
            rateLimitedUntil: state.rateLimitedUntil,
            snapshot: state.snapshot,
            operation: state.operation,
            onHowToBind: { showHowToBind = true },
            onTapBodyModel3d: { intent.onTapBodyModel3d() }
        )
    }
}

extension VehiclePage {

    struct Content: View {
        var intent: VehicleIntentProtocol
        /// 车辆图片来自 VSO 我的车辆列表（`saleModelImages`），无图不渲染假图
        var imageUrl: String?
        /// 车体图地址（MDM 渲染清单选出的 `imageUrl`）；nil = 回退营销图
        var bodyImageUrl: String? = nil
        /// 车体图重载令牌（换包但 URL 不变时强制重建 KFImage，避免命中旧位图缓存）
        var bodyImageReloadToken: Int = 0
        /// 3D 车模可用性（仅 available 时显示入口）
        var bodyModel3dAvailability: BodyModel3dAvailability = .unavailable
        var displayState: VehiclePageDisplayState
        var maskedVin: String?
        var displayName: String?
        /// 车控入口 busy（提交期间即时禁用 / loading，D-014-13）
        var actionBusy: [RemoteActionKind: Bool] = [:]
        /// 701003 限流倒计时终点（期间入口不可点）
        var rateLimitedUntil: Date?
        /// 快照视图态（逐字段值 + 采集时间 + 质量）
        var snapshot: SnapshotViewState
        /// 操作区九态视图态
        var operation: OperationViewState?
        var onHowToBind: () -> Void
        var onTapBodyModel3d: () -> Void = {}

        var body: some View {
            VStack(spacing: 0) {
                // 顶栏：保持原有底色，动效背景从这一行下方开始
                VehiclePage_TopBar(onTapScan: { intent.onTapScan() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.bottom, 10)
                    .background(AppTheme.colors.background)

                ScrollView {
                    VStack(spacing: AppTheme.layout.spacing) {
                        VehicleBindingStatusBanner(
                            displayState: displayState,
                            maskedVin: maskedVin,
                            onRetry: { intent.onTapRefreshBinding() }
                        )
                        if displayState == .unbound {
                            // 只有关系权威明确“当前账号未绑定”时才出现（关系查询能力缺失时不伪造）
                            VehicleUnboundCard(
                                imageUrl: imageUrl,
                                bodyImageUrl: bodyImageUrl,
                                bodyImageReloadToken: bodyImageReloadToken,
                                displayName: displayName,
                                maskedVin: maskedVin,
                                onScan: { intent.onTapScan() },
                                onHowToBind: onHowToBind,
                                onOrderDetail: { intent.onTapOrderDetail() }
                            )
                        } else {
                            vehicleContent()
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.bottom, 40)
                    // 整屏动效背景：作为内容的背景铺在顶栏下方，随内容一起上滑（不做卡片包裹）
                    .background(alignment: .top) {
                        VehicleAuroraBackdrop()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.colors.background.ignoresSafeArea())
        }

        /// 走查用：无 ScrollView 的直排内容（页面内部同样调用此方法）
        @ViewBuilder
        func vehicleContent() -> some View {
            // 车况摘要：车锁**只**取快照字段（无值为「未知」，严禁默认值 / mock 冒充）
            HStack(spacing: 12) {
                AppIcon(systemName: "car.front.waves.up")
                AppIcon(systemName: "key.radiowaves.forward")
                SnapshotFieldValueText(display: lockStateDisplay)
                    .font(AppTheme.fonts.subtext)
                    .bold()
                if lockStateIsStale {
                    Text("remote_field_quality_stale")
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.brand)
                }
                Divider().frame(height: 12).background(AppTheme.colors.borderStrong)
                Text("remote_snapshot_not_realtime_short")
                    .font(AppTheme.fonts.subtext)
                Spacer()
                AppIcon(systemName: "chevron.right")
                    .font(.system(size: 14))
            }
            .foregroundColor(AppTheme.colors.textSecondary)
            .padding(.horizontal, 4)

            // 综合续航：**只取快照 `TOTAL_RANGE`**（无值即未知，不推算、不回落 mock）
            VStack(spacing: 8) {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(totalRangeText)
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.colors.textPrimary)
                    Text("km")
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
            }
            .padding(.vertical, 10)

            // 能源分布卡片（快照 `BATTERY_SOC` / `EV_RANGE` / `FUEL_LEVEL_PERCENT`）
            VStack(spacing: 6) {
                HStack(spacing: 20) {
                    EnergyProgress(icon: "bolt.fill",
                                   value: evRange,
                                   percentage: batterySoc,
                                   color: AppTheme.colors.electric)
                    EnergyProgress(icon: "drop.fill",
                                   value: fuelRange,
                                   percentage: fuelLevel,
                                   color: AppTheme.colors.brand)
                }
                if energyDataExpired {
                    // STALE：值来自云端但已超 TTL，必须标注已过期（不得当作有效）
                    Text("remote_field_reason_stale_beyond_ttl")
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.brand)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            // 续航与能源分布直接浮在动效背景上（去掉卡片底 / 描边，避免把背景框成一块）
            .padding(.vertical, 4)

            // 车辆图片：车体图优先，无则回退 VSO 营销图；两者皆无则不渲染
            // 默认 2D 图片 + 「3D」图标入口（仅 3D available 时显示）；点击进入全屏 3D 查看
            vehicleImageArea

            // 快捷控车面板（锁 / 车窗 / 寻车）：硬朗档切角动作键，同一容器内分组
            VehicleControlPanel(entries: [
                // 图标反映“当前可执行的动作”：已落锁 → 解锁图标；未上锁 → 上锁图标
                VehicleControlEntry(id: "lock",
                                    icon: isLocked ? "lock.open.fill" : "lock.fill",
                                    fallbackAsset: "icon_lock",
                                    title: isLocked ? "解锁" : "上锁",
                                    isPrimary: true,
                                    loading: actionBusy[.lock] ?? false,
                                    enabled: isEntryEnabled(.lock)) {
                    isLocked ? intent.onTapUnlock() : intent.onTapLock()
                },
                // P1/P2 · TBD-P12：车窗入口保留，参数交互不可用（不调接口）
                VehicleControlEntry(id: "window",
                                    icon: windowSystemIcon ?? "window.vertical.open",
                                    fallbackAsset: "icon_window",
                                    title: windowActionName,
                                    loading: actionBusy[.window] ?? false,
                                    enabled: isEntryEnabled(.window)) {
                    intent.onTapWindow(action: windowAnyOpen ? .close : .open)
                },
                VehicleControlEntry(id: "find",
                                    icon: "dot.radiowaves.left.and.right",
                                    fallbackAsset: "icon_vehicle_search",
                                    title: "寻车",
                                    loading: actionBusy[.find] ?? false,
                                    enabled: isEntryEnabled(.find)) {
                    intent.onTapFind()
                }
            ])

            // 操作结果区（九态渲染唯一出口）
            if let operation {
                OperationResultCard(operation: operation,
                                    onRefresh: { intent.onTapRefreshOperation() },
                                    onRetry: { intent.onTapRefreshOperation() },
                                    onOpenInFlight: { intent.onTapRefreshOperation() })
            }

            // 快照明细列表已按 UI 调整移除（车况字段仍在车辆中心/车况页展示）

            // 功能模块
            VStack(spacing: AppTheme.layout.spacing) {
                // 原「常用功能」三个死控件无后端能力，已按 D-014-12 移除（不得以空 action 占位）

                FeatureSection(title: "车内环境", detailText: "调节") {
                    VStack(spacing: 20) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            // 缺值 / 暂不支持时不得沿用读数级字号，避免「大字报」式占位文案
                            SnapshotFieldValueText(display: cabinTemperatureDisplay)
                                .font(cabinTemperatureIsValue
                                      ? .system(size: 36, weight: .semibold, design: .rounded)
                                      : .system(size: 15, weight: .medium))
                                .foregroundColor(cabinTemperatureIsValue
                                                 ? AppTheme.colors.textPrimary
                                                 : AppTheme.colors.textSecondary)
                        }

                        HStack(spacing: 12) {
                            // 急速升温 → CLIMATE_ON；急速降温 → CLIMATE_OFF（入口保留，参数交互 TBD-P12）
                            QuickActionBtn(icon: "sun.max.fill", label: "急速升温", sub: "TBD-P12") {
                                intent.onTapClimate(action: .on)
                            }
                            QuickActionBtn(icon: "snowflake", label: "急速降温", sub: "TBD-P12") {
                                intent.onTapClimate(action: .off)
                            }
                        }
                    }
                }
            }
        }

        // MARK: 快照派生展示（无值即「未知」）

        private var isModel3dAvailable: Bool {
            bodyModel3dAvailability.isAvailable
        }

        /// 车辆图片区：2D 图优先（车体图 → 营销图），叠加仅 3D 可用时显示的「3D」入口；
        /// 2D 不可用但 3D 可用时保留中性占位区以免入口丢失。
        @ViewBuilder
        private var vehicleImageArea: some View {
            ZStack(alignment: .topTrailing) {
                if let displayImageUrl, let url = URL(string: displayImageUrl) {
                    VehicleHeroCar(url: url, reloadToken: bodyImageReloadToken)
                } else if isModel3dAvailable {
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .fill(AppTheme.colors.surface1)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                        )
                        .frame(height: 180)
                        .accessibilityHidden(true)
                }
                if isModel3dAvailable {
                    Button(action: onTapBodyModel3d) {
                        Text("3D")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(AppTheme.colors.brand)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(AppTheme.colors.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L10n.vehicle_model_3d_entry))
                    .padding(.top, 12)
                    .padding(.trailing, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }

        /// 图片展示优先级：车体图（MDM manifest 选出的 imageUrl）→ VSO 营销图 → 不渲染
        private var displayImageUrl: String? {
            if VehicleBodyImageURL.isValid(bodyImageUrl) { return bodyImageUrl }
            return VehicleBodyImageURL.isValid(imageUrl) ? imageUrl : nil
        }

        private var lockField: SnapshotFieldViewState? {
            snapshot.fields.first { $0.fieldCode == RemoteControlFieldCatalog.lockState }
        }

        private var lockStateDisplay: FieldValueDisplay {
            lockField?.valueDisplay ?? .localizedKey(SnapshotFieldPresenter.valueUnknownKey)
        }

        private var isLocked: Bool {
            // 动作方向按“展示中的锁态”推导：VALID 与 STALE 均可用（STALE 会在摘要标注已过期）
            guard let field = lockField,
                  field.quality == .valid || field.quality == .stale,
                  case let .localizedKey(key) = field.valueDisplay else { return false }
            return key == SnapshotFieldPresenter.valueLockedKey
        }

        /// 锁态已过期（STALE/超 expiresAt）：展示值可用，但必须在摘要标注
        private var lockStateIsStale: Bool {
            guard let field = lockField else { return false }
            return field.quality == .stale || field.isExpired
        }

        // MARK: 车窗动作态（快照四窗开度）

        private var windowPositions: [Double] {
            RemoteControlFieldCatalog.windowFieldCodes.compactMap { snapshotField($0)?.numericValue }
        }

        /// 四窗全部有值才算“车窗状态已知”；否则不臆测动作方向
        private var windowStateKnown: Bool {
            windowPositions.count == RemoteControlFieldCatalog.windowFieldCodes.count
        }

        private var windowAnyOpen: Bool {
            windowStateKnown && windowPositions.contains { $0 > 0 }
        }

        private var windowActionName: String {
            guard windowStateKnown else { return "车窗" }
            return windowAnyOpen ? "关窗" : "开窗"
        }

        private var windowSystemIcon: String? {
            guard windowStateKnown else { return nil }
            return windowAnyOpen ? "window.vertical.closed" : "window.vertical.open"
        }

        /// 能源四项存在过期（STALE/超 expiresAt）→ 顶部摘要必须标注「数据已过期」
        private var energyDataExpired: Bool {
            [RemoteControlFieldCatalog.totalRange,
             RemoteControlFieldCatalog.evRange,
             RemoteControlFieldCatalog.batterySoc,
             RemoteControlFieldCatalog.fuelLevelPercent]
                .compactMap { snapshotField($0) }
                .contains { $0.quality == .stale || $0.isExpired }
        }

        /// 车内温度为真实读数（而非「暂不支持 / 未知」占位）才使用读数级排版
        private var cabinTemperatureIsValue: Bool {
            if case .text = cabinTemperatureDisplay { return true }
            return false
        }

        private var cabinTemperatureDisplay: FieldValueDisplay {
            guard let field = snapshot.fields.first(where: { $0.fieldCode == RemoteControlFieldCatalog.climateCabinTemp }) else {
                // P2 字段本期末启用：缺失按「暂不支持」，不得显示为「未知/数据异常」
                return .localizedKey("remote_field_reason_not_supported")
            }
            return field.valueDisplay
        }

        // MARK: 快照派生展示（能源）

        private func snapshotField(_ code: String) -> SnapshotFieldViewState? {
            snapshot.fields.first { $0.fieldCode.uppercased() == code.uppercased() }
        }

        /// 综合续航文字（无有效值 → 「未知」）
        private var totalRangeText: String {
            guard let value = snapshotField(RemoteControlFieldCatalog.totalRange)?.numericValue else {
                return NSLocalizedString(SnapshotFieldPresenter.valueUnknownKey, comment: "")
            }
            return Self.trimmed(value)
        }

        private var batterySoc: Int? {
            snapshotField(RemoteControlFieldCatalog.batterySoc)?.numericValue.map { Int($0.rounded()) }
        }

        private var evRange: Double? {
            snapshotField(RemoteControlFieldCatalog.evRange)?.numericValue
        }

        private var fuelLevel: Int? {
            snapshotField(RemoteControlFieldCatalog.fuelLevelPercent)?.numericValue.map { Int($0.rounded()) }
        }

        /// 燃油续航：仅当 `TOTAL_RANGE` 与 `EV_RANGE` 均为有效值时派生（总续航 − 纯电续航）
        private var fuelRange: Double? {
            guard let total = snapshotField(RemoteControlFieldCatalog.totalRange)?.numericValue,
                  let ev = evRange else { return nil }
            let derived = total - ev
            return derived >= 0 ? derived : nil
        }

        private static func trimmed(_ value: Double) -> String {
            if value == value.rounded() {
                return String(Int(value))
            }
            return String(format: "%.1f", value)
        }

        /// 限流期间入口不可点；busy 时入口禁用
        private func isEntryEnabled(_ kind: RemoteActionKind) -> Bool {
            if actionBusy[kind] == true { return false }
            if let until = rateLimitedUntil, Date() < until { return false }
            return true
        }
    }
}

// MARK: - 辅助组件
private struct EnergyProgress: View {
    var icon: String
    /// 续航（km）；nil = 无有效值 → 显示「未知」
    var value: Double?
    /// 百分比；nil = 无有效值
    var percentage: Int?
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                AppIcon(systemName: icon).font(.system(size: 10)).foregroundColor(color)
                Text(valueText).font(.system(size: 14, weight: .bold)).foregroundColor(AppTheme.colors.textPrimary)
                Spacer()
                Text(percentageText).font(.system(size: 10)).foregroundColor(AppTheme.colors.textSecondary)
            }
            AppProgressBar(percentage: Double(percentage ?? 0), tint: color, height: 4)
        }
    }

    private var valueText: String {
        guard let value else { return NSLocalizedString(SnapshotFieldPresenter.valueUnknownKey, comment: "") }
        if value == value.rounded() {
            return "\(Int(value))km"
        }
        return String(format: "%.1fkm", value)
    }

    private var percentageText: String {
        guard let percentage else { return "--" }
        return "\(percentage)%"
    }
}

private struct FeatureSection<Content: View>: View {
    var title: String
    var detailText: String
    let content: Content
    init(title: String, detailText: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detailText = detailText
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(AppTheme.fonts.title1).foregroundColor(AppTheme.colors.textPrimary)
                Spacer()
                Text(detailText).font(AppTheme.fonts.subtext).foregroundColor(AppTheme.colors.textSecondary)
                AppIcon(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(AppTheme.colors.textTertiary)
            }
            content
        }
        .appCardStyle()
    }
}

private struct FeatureGridSection<Content: View>: View {
    var title: String
    var detailText: String
    let content: Content
    init(title: String, detailText: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detailText = detailText
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(AppTheme.fonts.title1).foregroundColor(AppTheme.colors.textPrimary)
                Spacer()
                Text(detailText).font(AppTheme.fonts.subtext).foregroundColor(AppTheme.colors.textSecondary)
                AppIcon(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(AppTheme.colors.textTertiary)
            }
            HStack(spacing: 0) { content }
        }
        .appCardStyle()
    }
}

private struct FeatureItem: View {
    var icon: String
    var name: String
    var body: some View {
        VStack(spacing: 12) {
            AppIcon(systemName: icon, size: AppTheme.layout.iconSize, tint: AppTheme.colors.brand)
            Text(name).font(.system(size: 12)).foregroundColor(AppTheme.colors.textPrimary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct QuickActionBtn: View {
    var icon: String
    var label: String
    var sub: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                AppIcon(systemName: icon, size: AppTheme.layout.iconSize, tier: .vehicle, tint: AppTheme.colors.textPrimary)
                Text(label).font(.system(size: 11)).foregroundColor(AppTheme.colors.textPrimary)
                Text(sub).font(.system(size: 10)).foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(AppTheme.surfaces.key)
            .background(AppTheme.surfaces.keySheen, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 失败提示（alert(item:) 需要 Identifiable）

extension VehicleBindingFailure: Identifiable {
    var id: String {
        switch self {
        case .server(let message):
            return "server:\(message ?? "")"
        default:
            return localizationKey
        }
    }
}
