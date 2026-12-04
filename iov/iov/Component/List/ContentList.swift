//
//  ContentList.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct ContentList: View {
    var title: String = "标题"
    var content: String = "内容"
    var action: (() -> Void)?
    var body: some View {
        Button(action: {
            self.action?()
        }) {
            HStack {
                HStack {
                    Text(title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 10)
                    Spacer()
                    Text(content)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    AppIcon(systemName: "chevron.right")
                        .padding(.trailing, 10)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
                .padding(.bottom, 30)
                .modifier(BottomLineModifier())
            }
            .padding(.top, 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ContentList_Previews: PreviewProvider {
    static var previews: some View {
        ContentList(){ }
    }
}
