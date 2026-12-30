//
//  TestDriveReportView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

/// 我的试驾（试驾报告）：空态 + 预约入口。
/// 视觉语言与「我的」域其它页面保持一致：TopBackTitleBar + 卡片容器 + 统一主题 token。
struct TestDriveReportView: View {

    @StateObject var container: MviContainer<TestDriveReportIntentProtocol, TestDriveReportModelStateProtocol>
    private var intent: TestDriveReportIntentProtocol { container.intent }
    private var state: TestDriveReportModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("test_drive_report_title"))

            ScrollView {
                VStack(spacing: AppTheme.layout.sectionSpacing) {
                    banner
                    emptyCard
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
    }

    // MARK: - 内容

    private var banner: some View {
        Image("test-drive-report-banner")
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }

    private var emptyCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.surface2)
                Circle()
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                AppIcon(systemName: "car.fill", size: 26, tint: AppTheme.colors.brand)
            }
            .frame(width: 64, height: 64)

            Text(LocalizedStringKey("test_drive_report_empty"))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 12) {
                TestDrivePrimaryButton(titleKey: "crm_book_test_drive") {
                    intent.onTapBookTestDrive()
                }

                Button {
                    intent.onTapMyAppointments()
                } label: {
                    Text(LocalizedStringKey("crm_my_appointments"))
                }
                .buttonStyle(AppSecondaryButtonStyle())
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .appCardStyle()
    }
}

#if DEBUG
struct TestDriveReportView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        TestDriveReportView(container: TestDriveReportView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
#endif
