//
//  InfoTip.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/12.
//

import SwiftUI

struct InfoTip: View {
    let text: String
    @State var time = 0.0
    var duration = 3.0
    var body: some View {
        VStack {
            Spacer()
            HStack {
                Text(text)
                    .padding(10)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .background(AppTheme.colors.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard))
                    .transition(.opacity)
                    .opacity(time == duration ? 0 : 1)
            }
            .padding(.bottom, 50)
        }
        .onAppear(perform: {
            withAnimation (.easeOut(duration: duration).delay(3)) {
                self.time = duration
            }
        })
    }
}

struct InfoTip_Previews: PreviewProvider {
    static var previews: some View {
        InfoTip(text: "信息提示", duration: 60)
    }
}
