//
//  VehicleSnapshotViews.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  快照字段行 / 整体质量徽标 / 操作结果卡 / 逐目标列表 / 迟到结果附注（IOS-APP-DSN-CR-014 §4 / §10）
//
//  纪律：
//  - 只渲染 `SnapshotViewState` / `OperationViewState` 提供的内容，**不内置任何默认值**；
//  - 中间态不使用成功色调；`PARTIAL` 必须逐目标展示；
//  - 迟到结果只作附注，不改写主结果。
//

import SwiftUI

// MARK: - 字段值

/// 字段值渲染：已格式化数值直接用，其余走本地化 key
struct SnapshotFieldValueText: View {
    var display: FieldValueDisplay

    var body: some View {
        switch display {
        case let .text(text):
            Text(text)
        case let .localizedKey(key):
            Text(LocalizedStringKey(key))
        }
    }
}

/// 单字段行：标题 + 值 + 质量 + 采集时间 + 过期 / 原因说明
struct SnapshotFieldRow: View {
    var field: SnapshotFieldViewState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                if let titleKey = field.titleKey {
                    Text(LocalizedStringKey(titleKey))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.fontSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(field.fieldCode)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.fontSecondary)
                        if let unsupported = field.unsupportedTitleKey {
                            Text(LocalizedStringKey(unsupported))
                                .font(.system(size: 10))
                                .foregroundColor(AppTheme.colors.fontTertiary)
                        }
                    }
                }
                Spacer()
                SnapshotFieldValueText(display: field.valueDisplay)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.fontPrimary)
            }

            HStack(spacing: 8) {
                Text(LocalizedStringKey(field.qualityKey))
                    .font(.system(size: 10))
                    .foregroundColor(qualityColor)
                if field.isExpired {
                    Text("remote_field_expired")
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.brandMain)
                }
                if let collectedAt = field.collectedAt {
                    HStack(spacing: 2) {
                        Text("remote_field_collected_at")
                        Text(timestamp(collectedAt))
                    }
                    .font(.system(size: 10))
                    .foregroundColor(AppTheme.colors.fontTertiary)
                }
                if let reasonKey = field.reasonKey {
                    Text(LocalizedStringKey(reasonKey))
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.fontTertiary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var qualityColor: Color {
        switch field.quality {
        case .valid: return AppTheme.colors.fontTertiary
        case .stale: return AppTheme.colors.brandMain
        case .invalid, .unknownRaw: return AppTheme.colors.fontSecondary
        case .unsupported, .unknown: return AppTheme.colors.fontTertiary
        }
    }

    private func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - 快照区块

struct VehicleSnapshotSection: View {
    var snapshot: SnapshotViewState
    var state: VehicleTypes.Model.SnapshotState
    var onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("remote_snapshot_title")
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.fontPrimary)
                Spacer()
                Text(LocalizedStringKey(snapshot.overallQualityKey))
                    .font(.system(size: 11))
                    .foregroundColor(overallColor)
                Button(action: onRetry) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                        .foregroundColor(AppTheme.colors.fontSecondary)
                }
                .buttonStyle(.plain)
            }

            if let snapshotAt = snapshot.snapshotAt {
                HStack(spacing: 2) {
                    Text("remote_snapshot_last_sync")
                    Text(timestamp(snapshotAt))
                }
                .font(.system(size: 11))
                .foregroundColor(AppTheme.colors.fontTertiary)
            }
            if let notRealtimeKey = snapshot.notRealtimeKey {
                Text(LocalizedStringKey(notRealtimeKey))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontTertiary)
            }
            if snapshot.showsOldestField, let oldest = snapshot.oldestCollectedAt {
                HStack(spacing: 2) {
                    Text("remote_snapshot_oldest_field")
                    Text(timestamp(oldest))
                }
                .font(.system(size: 11))
                .foregroundColor(AppTheme.colors.fontTertiary)
            }

            content
        }
        .appCardStyle()
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView().tint(AppTheme.colors.brandMain)
        case .content:
            if snapshot.fields.isEmpty {
                emptyView
            } else {
                ForEach(snapshot.fields) { field in
                    SnapshotFieldRow(field: field)
                    Divider().background(Color.white.opacity(0.08))
                }
            }
        case .empty:
            emptyView
        case let .failed(messageKey):
            VStack(alignment: .leading, spacing: 6) {
                Text(LocalizedStringKey(messageKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontSecondary)
                if !snapshot.fields.isEmpty {
                    // 读取失败：保留旧快照 + 标注待刷新
                    ForEach(snapshot.fields) { field in
                        SnapshotFieldRow(field: field)
                    }
                }
            }
        }
    }

    private var emptyView: some View {
        Text("remote_snapshot_empty")
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.fontSecondary)
    }

    private var overallColor: Color {
        switch snapshot.overallQuality {
        case .fresh: return AppTheme.colors.brandMain
        case .partial, .stale: return AppTheme.colors.brandMain.opacity(0.7)
        case .unknown, .unknownRaw: return AppTheme.colors.fontTertiary
        }
    }

    private func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - 操作结果卡

struct OperationResultCard: View {
    var operation: OperationViewState
    var onRefresh: () -> Void
    var onRetry: (() -> Void)?
    var onOpenInFlight: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LocalizedStringKey(operation.headlineKey))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(toneColor)
                Spacer()
                if operation.allowsPolling {
                    ProgressView().tint(AppTheme.colors.brandMain)
                } else if operation.allowsRefresh {
                    Button(action: onRefresh) {
                        Text("remote_op_refresh_result")
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.colors.fontSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let detailKey = operation.detailKey {
                Text(LocalizedStringKey(detailKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontSecondary)
            }
            if operation.ackSlow {
                Text("remote_op_ack_slow")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontTertiary)
            }
            if let wakeNote = operation.wakeNoteKey {
                Text(LocalizedStringKey(wakeNote))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontSecondary)
            }
            if let dispatchNote = operation.dispatchNoteKey {
                Text(LocalizedStringKey(dispatchNote))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontSecondary)
            }
            if let reasonNote = operation.reasonNoteKey {
                Text(LocalizedStringKey(reasonNote))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontSecondary)
            }
            if !operation.vehicleStateConfirmed && operation.isTerminal {
                Text("remote_op_state_unconfirmed")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontTertiary)
            }

            // PARTIAL / 多目标：逐目标展示，不汇总成单一结论
            if !operation.targetResults.isEmpty {
                Divider().background(Color.white.opacity(0.08))
                ForEach(operation.targetResults) { target in
                    TargetResultRow(target: target)
                }
            }

            if !operation.missingFieldKeys.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(operation.missingFieldKeys, id: \.self) { key in
                        HStack(spacing: 4) {
                            Text("remote_op_field_not_updated")
                            Text(LocalizedStringKey(key))
                        }
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.colors.fontTertiary)
                    }
                }
            }

            if let late = operation.lateResult {
                LateResultNote(late: late)
            }

            if operation.allowsRetry, let onRetry {
                Button(action: onRetry) {
                    Text("remote_op_retry")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .foregroundColor(AppTheme.colors.brandMain)
            }
        }
        .appCardStyle()
    }

    private var toneColor: Color {
        switch operation.tone {
        case .success: return AppTheme.colors.brandMain
        case .warning: return AppTheme.colors.brandMain.opacity(0.8)
        case .failure: return Color(hex: "#FF5A5F")
        case .neutral: return AppTheme.colors.fontPrimary
        }
    }
}

/// 逐目标行：目标本地化名称 + 目标状态 + 目标原因（只作用于该行）
struct TargetResultRow: View {
    var target: TargetResultViewState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let titleKey = target.titleKey {
                Text(LocalizedStringKey(titleKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontPrimary)
            } else {
                Text(target.targetKey)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontPrimary)
            }
            Spacer()
            Text(LocalizedStringKey(target.stateKey))
                .font(.system(size: 12))
                .foregroundColor(target.isSuccess ? AppTheme.colors.brandMain : AppTheme.colors.fontSecondary)
            if let reasonKey = target.reasonKey {
                Text(LocalizedStringKey(reasonKey))
                    .font(.system(size: 10))
                    .foregroundColor(AppTheme.colors.fontTertiary)
            }
        }
    }
}

/// 迟到结果附注：只展示，不改写 `state` / `result`
struct LateResultNote: View {
    var late: LateResultViewState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("remote_op_late_result_title")
                .font(.system(size: 11))
                .foregroundColor(AppTheme.colors.fontTertiary)
            if let outcomeKey = late.outcomeKey {
                Text(LocalizedStringKey(outcomeKey))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.fontSecondary)
            }
            if let vehicleResultAt = late.vehicleResultAt {
                HStack(spacing: 2) {
                    Text("remote_op_late_result_at")
                    Text(formatted(vehicleResultAt))
                }
                .font(.system(size: 10))
                .foregroundColor(AppTheme.colors.fontTertiary)
            }
        }
    }

    private func formatted(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
