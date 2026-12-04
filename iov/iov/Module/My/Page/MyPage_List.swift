//
//  MyView_List.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension MyPage {
    struct List: View {
        var icon: String
        var title: String
        var action: (() -> Void)?
        var body: some View {
            Button(action: { action?() }) {
                VStack {
                    HStack {
                        AppIcon(systemName: icon)
                            .font(.system(size: 18))
                            .padding(.trailing, 20)
                        Text(title)
                            .font(.system(size: 18))
                        Spacer()
                        AppIcon(systemName: "chevron.right")
                            .font(.system(size: 18))
                    }
                    .padding(.top, 25)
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
    MyPage.List(icon: "doc.plaintext", title: "标题")
}
