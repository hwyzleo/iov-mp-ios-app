//
//  VehicleServiceView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct VehicleServicePage: View {
    var body: some View {
        TopBackTitleBar(title: "全部功能和服务")
        VStack {
            HStack {
                Text("首页常用功能")
                    .font(.system(size: 18))
                    .bold()
                Spacer()
                Text("自定义")
            }
            HStack {
                VStack {
                    AppIcon(systemName: "car.top.lane.dashed.badge.steeringwheel")
                        .font(.system(size: 34))
                    Text("智驾学习")
                        .font(.system(size: 14))
                }
                Spacer()
                VStack {
                    AppIcon(systemName: "key")
                        .font(.system(size: 30))
                    Text("蓝牙钥匙")
                        .font(.system(size: 14))
                }
                Spacer()
                VStack {
                    AppIcon(systemName: "figure.child.and.lock")
                        .font(.system(size: 34))
                    Text("车辆授权")
                        .font(.system(size: 14))
                }
            }
            .padding(30)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusHard)
            Spacer()
                .frame(height: 30)
            HStack {
                Text("车控车设")
                    .font(.system(size: 18))
                    .bold()
                Spacer()
            }
            VStack {
                HStack {
                    VStack {
                        AppIcon(systemName: "car.top.lane.dashed.badge.steeringwheel")
                            .font(.system(size: 34))
                        Text("智驾学习")
                            .font(.system(size: 14))
                    }
                    Spacer()
                    VStack {
                        AppIcon(systemName: "key")
                            .font(.system(size: 30))
                        Text("蓝牙钥匙")
                            .font(.system(size: 14))
                    }
                    Spacer()
                    VStack {
                        AppIcon(systemName: "figure.child.and.lock")
                            .font(.system(size: 34))
                        Text("车辆授权")
                            .font(.system(size: 14))
                    }
                }
                Spacer()
                    .frame(height: 30)
                HStack {
                    VStack {
                        AppIcon(systemName: "pawprint")
                            .font(.system(size: 34))
                        Text("宠物模式")
                            .font(.system(size: 14))
                    }
                    Spacer()
                    VStack {
                        AppIcon(systemName: "key")
                            .font(.system(size: 30))
                        Text("蓝牙钥匙")
                            .font(.system(size: 14))
                    }
                    Spacer()
                    VStack {
                        AppIcon(systemName: "figure.child.and.lock")
                            .font(.system(size: 34))
                        Text("车辆授权")
                            .font(.system(size: 14))
                    }
                }
            }
            .padding(30)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusHard)
            Spacer()
                .frame(height: 30)
            Spacer()
        }
        .padding(20)
    }
}

#Preview {
    VehicleServicePage()
}
