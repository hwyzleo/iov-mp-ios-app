//
//  VehicleAcSeatView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct VehicleAcSeatPage: View {
    var body: some View {
        VStack {
            ZStack {
                HStack {
                    AppIcon(systemName: "chevron.backward")
                    Spacer()
                }
                HStack {
                    Spacer()
                    Text("更多设置")
                        .font(.system(size: 14))
                        .foregroundColor(AppTheme.colors.warning)
                }
                HStack {
                    Spacer()
                    Text("空调")
                        .font(.system(size: 18))
                        .bold()
                    Spacer()
                        .frame(width: 20)
                    Text("座椅")
                        .font(.system(size: 18))
                    Spacer()
                }
            }
            ScrollView {
                VehicleAcSeatPage_Ac()
            }
        }
        .padding(20)
    }
}

#Preview {
    VehicleAcSeatPage()
}
