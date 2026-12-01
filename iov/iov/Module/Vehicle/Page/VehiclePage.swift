//
//  VehiclePage.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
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
                    .tint(AppTheme.colors.brandMain)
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
        .modifier(VehicleRouter(
            subjects: state.routerSubject,
            intent: intent
        ))
    }

    @ViewBuilder
    private var contentView: some View {
        Content(
            intent: intent,
            vehicle: state.vehicle,
            displayState: state.displayState,
            maskedVin: state.maskedVin,
            displayName: VehicleManager.shared.getCurrentVehicle()?.displayName,
            actionBusy: state.actionBusy,
            rateLimitedUntil: state.rateLimitedUntil,
            snapshot: state.snapshot,
            snapshotState: state.snapshotState,
            operation: state.operation,
            onHowToBind: { showHowToBind = true }
        )
    }
}

extension VehiclePage {

    struct Content: View {
        var intent: VehicleIntentProtocol
        var vehicle: Vehicle?
        var displayState: VehiclePageDisplayState
        var maskedVin: String?
        var displayName: String?
        /// 车控入口 busy（提交期间即时禁用 / loading，D-014-13）
        var actionBusy: [RemoteActionKind: Bool] = [:]
        /// 701003 限流倒计时终点（期间入口不可点）
        var rateLimitedUntil: Date?
        /// 快照视图态（逐字段值 + 采集时间 + 质量）
        var snapshot: SnapshotViewState
        var snapshotState: VehicleTypes.Model.SnapshotState = .loading
        /// 操作区九态视图态
        var operation: OperationViewState?
        var onHowToBind: () -> Void

        var body: some View {
            VStack(spacing: 0) {
                // 解决状态栏重叠
                Spacer().frame(height: kStatusBarHeight)

                VehiclePage_TopBar(onTapScan: { intent.onTapScan() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.bottom, 10)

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
                                vehicle: vehicle,
                                displayName: displayName,
                                maskedVin: maskedVin,
                                onScan: { intent.onTapScan() },
                                onHowToBind: onHowToBind,
                                onOrderDetail: { intent.onTapOrderDetail() }
                            )
                        } else if let vehicle = vehicle {
                            vehicleContent(vehicle)
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.bottom, 40)
                }
            }
            .appBackground()
        }

        @ViewBuilder
        private func vehicleContent(_ vehicle: Vehicle) -> some View {
            // 车况摘要：车锁**只**取快照字段（无值为「未知」，严禁默认值 / mock 冒充）
            HStack(spacing: 12) {
                Image(systemName: "car.front.waves.up")
                Image(systemName: "key.radiowaves.forward")
                SnapshotFieldValueText(display: lockStateDisplay)
                    .font(AppTheme.fonts.subtext)
                    .bold()
                Divider().frame(height: 12).background(Color.white.opacity(0.2))
                Text("remote_snapshot_not_realtime_short")
                    .font(AppTheme.fonts.subtext)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
            }
            .foregroundColor(AppTheme.colors.fontSecondary)
            .padding(.horizontal, 4)

            // 续航里程（`getVehicleIndex` 保留位，非远控字段）
            VStack(spacing: 8) {
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(vehicle.drivingRange)")
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.colors.fontPrimary)
                    Text("km")
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.fontSecondary)
                }
                Text("WLTC 综合续航")
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontTertiary)
            }
            .padding(.vertical, 10)

            // 能源分布卡片
            HStack(spacing: 20) {
                EnergyProgress(icon: "bolt.fill", value: vehicle.electricDrivingRange, percentage: vehicle.electricPercentage, color: Color(hex: "#00E676"))
                EnergyProgress(icon: "drop.fill", value: vehicle.fuelDrivingRange, percentage: vehicle.fuelPercentage, color: AppTheme.colors.brandMain)
            }
            .appCardStyle()

            // 车辆图片预览
            if let bodyImg = vehicle.bodyImg, let url = URL(string: bodyImg) {
                KFImage(url)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 180)
                    .padding(.vertical, 10)
            }

            // 快捷控车入口（锁 / 车窗 / 寻车）
            HStack {
                ControlButton(icon: "icon_lock",
                              name: isLocked ? "解锁" : "上锁",
                              loading: actionBusy[.lock] ?? false,
                              enabled: isEntryEnabled(.lock)) {
                    isLocked ? intent.onTapUnlock() : intent.onTapLock()
                }
                Spacer()
                // P1/P2 · TBD-P12：车窗入口保留，参数交互不可用（不调接口）
                ControlButton(icon: "icon_window",
                              name: "车窗",
                              loading: actionBusy[.window] ?? false,
                              enabled: isEntryEnabled(.window)) {
                    intent.onTapWindow(action: .open)
                }
                Spacer()
                ControlButton(icon: "icon_vehicle_search",
                              name: "寻车",
                              loading: actionBusy[.find] ?? false,
                              enabled: isEntryEnabled(.find)) {
                    intent.onTapFind()
                }
            }
            .padding(.horizontal, 10)

            // 操作结果区（九态渲染唯一出口）
            if let operation {
                OperationResultCard(operation: operation,
                                    onRefresh: { intent.onTapRefreshOperation() },
                                    onRetry: { intent.onTapRefreshOperation() },
                                    onOpenInFlight: { intent.onTapRefreshOperation() })
            }

            // 快照区（逐字段值 + 采集时间 + 质量）
            VehicleSnapshotSection(snapshot: snapshot,
                                   state: snapshotState,
                                   onRetry: { intent.onTapRefreshSnapshot() })

            // 功能模块
            VStack(spacing: AppTheme.layout.spacing) {
                // 原「常用功能」三个死控件无后端能力，已按 D-014-12 移除（不得以空 action 占位）

                FeatureSection(title: "车内环境", detailText: "调节") {
                    VStack(spacing: 20) {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            SnapshotFieldValueText(display: cabinTemperatureDisplay)
                                .font(.system(size: 36, weight: .medium, design: .rounded))
                                .foregroundColor(AppTheme.colors.fontPrimary)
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

        private var lockField: SnapshotFieldViewState? {
            snapshot.fields.first { $0.fieldCode == RemoteControlFieldCatalog.lockState }
        }

        private var lockStateDisplay: FieldValueDisplay {
            lockField?.valueDisplay ?? .localizedKey(SnapshotFieldPresenter.valueUnknownKey)
        }

        private var isLocked: Bool {
            if case let .localizedKey(key) = lockStateDisplay {
                return key == SnapshotFieldPresenter.valueLockedKey
            }
            return false
        }

        private var cabinTemperatureDisplay: FieldValueDisplay {
            guard let field = snapshot.fields.first(where: { $0.fieldCode == RemoteControlFieldCatalog.climateCabinTemp }) else {
                return .localizedKey(SnapshotFieldPresenter.valueUnknownKey)
            }
            return field.valueDisplay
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
    var value: Int
    var percentage: Int
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10)).foregroundColor(color)
                Text("\(value)km").font(.system(size: 14, weight: .bold)).foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                Text("\(percentage)%").font(.system(size: 10)).foregroundColor(AppTheme.colors.fontSecondary)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.05)).frame(height: 4)
                Capsule().fill(color).frame(width: 60 * CGFloat(percentage) / 100, height: 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ControlButton: View {
    var icon: String
    var name: String
    var loading: Bool
    /// 能力门禁 / 限流 / busy 期间不可点（不可点即不得渲染 loading 之外的活性）
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                ZStack {
                    Circle().fill(AppTheme.colors.cardBackground).frame(width: 60, height: 60)
                    if loading {
                        ProgressView().tint(AppTheme.colors.brandMain)
                    } else {
                        Image(icon)
                            .resizable()
                            .renderingMode(.template)
                            .foregroundColor(enabled ? AppTheme.colors.fontPrimary : AppTheme.colors.fontTertiary)
                            .frame(width: 24, height: 24)
                    }
                }
            }
            .disabled(!enabled || loading)
            Text(name).font(AppTheme.fonts.subtext).foregroundColor(AppTheme.colors.fontSecondary)
        }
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
                Text(title).font(AppTheme.fonts.title1).foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                Text(detailText).font(AppTheme.fonts.subtext).foregroundColor(AppTheme.colors.fontSecondary)
                Image(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(AppTheme.colors.fontTertiary)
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
                Text(title).font(AppTheme.fonts.title1).foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                Text(detailText).font(AppTheme.fonts.subtext).foregroundColor(AppTheme.colors.fontSecondary)
                Image(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(AppTheme.colors.fontTertiary)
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
            Image(systemName: icon).font(.system(size: 22)).foregroundColor(AppTheme.colors.brandMain)
            Text(name).font(.system(size: 12)).foregroundColor(AppTheme.colors.fontPrimary)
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
                Image(systemName: icon).font(.system(size: 18)).foregroundColor(AppTheme.colors.fontPrimary)
                Text(label).font(.system(size: 11)).foregroundColor(AppTheme.colors.fontPrimary)
                Text(sub).font(.system(size: 10)).foregroundColor(AppTheme.colors.fontSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(AppTheme.layout.radiusSmall)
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
