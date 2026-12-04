//
//  TitleList.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation
import SwiftUI

struct TitleList: View {
    var title: String = "标题"
    var iconName: String = ""
    var action: (() -> Void)?
    var body: some View {
        VStack {
            Button(action: {
                self.action?()
            }) {
                HStack {
                    if(iconName.count > 0) {
                        Image(iconName)
                            .resizable()
                            .frame(width: 25, height: 25)
                            .padding(.trailing, 10)
                    }
                    Text(title)
                    Spacer()
                    AppIcon(systemName: "chevron.right")
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
                .padding(.top, 20)
                .padding(.bottom, 20)
                .modifier(BottomLineModifier())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct TitleList_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        TitleList()
    }
}
