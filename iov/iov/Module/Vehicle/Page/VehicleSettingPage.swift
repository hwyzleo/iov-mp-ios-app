//
//  VehicleSettingView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct VehicleSettingPage: View {
    @State var clearCount: Int = 0
    /// 订阅车辆数据变化，避免在 body 中读取非响应式单例
    @ObservedObject private var vehicleManager = VehicleManager.shared
    
    var body: some View {
        TopBackTitleBar(title: "车辆设置")
        VStack {
            Button(action: {
                clearCount = clearCount + 1
                if(clearCount > 5) {
                    VehicleManager.shared.clear()
                }
            }) {
                HStack {
                    Text("车辆信息")
                        .font(.system(size: 18))
                        .bold()
                    if(vehicleManager.hasVehicle()) {
                        Text("(1)")
                            .font(.system(size: 18))
                            .bold()
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            Spacer()
                .frame(height: 40)
            HStack {
                Text("车辆名称")
                Spacer()
                Text("开源汽车")
                    .foregroundColor(AppTheme.colors.textSecondary)
                AppIcon(systemName: "chevron.right")
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Divider()
                .padding(.top, 20)
                .padding(.bottom, 20)
            HStack {
                Text("车架号")
                Spacer()
                Text("VIN00000000000000")
                    .foregroundColor(AppTheme.colors.textSecondary)
                AppIcon(systemName: "doc.on.doc")
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Divider()
                .padding(.top, 20)
                .padding(.bottom, 20)
            HStack {
                Text("实名认证")
                Spacer()
                AppIcon(systemName: "chevron.right")
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Divider()
                .padding(.top, 20)
                .padding(.bottom, 20)
            HStack {
                Text("车辆软件版本")
                Spacer()
                AppIcon(systemName: "chevron.right")
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Divider()
                .padding(.top, 20)
                .padding(.bottom, 20)
            HStack {
                Text("紧急联系人")
                Spacer()
                Text("设置")
                    .foregroundColor(AppTheme.colors.textSecondary)
                AppIcon(systemName: "chevron.right")
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Spacer()
        }
        .padding(20)
    }
}

#Preview {
    VehicleSettingPage()
}
