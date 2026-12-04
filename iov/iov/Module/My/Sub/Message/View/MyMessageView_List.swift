//
//  MyMessageView_List.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension MyMessageView {
    struct List: View {
        var icon: String
        var title: String
        var action: (() -> Void)?
        
        var body: some View {
            Button(action: { action?() }) {
                VStack {
                    HStack {
                        HStack {
                            AppIcon(systemName: icon)
                                .font(.system(size: 20))
                        }
                        .frame(width: 60, height: 60)
                        .background(AppTheme.colors.surface2)
                        .clipShape(Circle())
                        .shadow(color: AppTheme.colors.shadowSoft, radius: 1, x: 0, y: 0)
                        .buttonStyle(.plain)
                        VStack(alignment: .leading) {
                            Text(title)
                                .font(.system(size: 18))
                                .bold()
                                .padding(.bottom, 10)
                            Text("暂无消息")
                                .font(.system(size: 16))
                        }
                        .padding(.leading, 10)
                        Spacer()
                    }
                    .padding(.top, 25)
                    .padding(.leading, 5)
                    .padding(.trailing, 5)
                    Divider()
                        .padding(.top, 25)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

#Preview {
    MyMessageView.List(icon: "text.bubble.fill", title: "标题")
}
