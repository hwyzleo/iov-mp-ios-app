//
//  MyArticleView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MyArticleView: View {
    
    @StateObject var container: MviContainer<MyArticleIntentProtocol, MyArticleModelStateProtocol>
    private var intent: MyArticleIntentProtocol { container.intent }
    private var state: MyArticleModelStateProtocol { container.model }
    @EnvironmentObject var appGlobalState: AppGlobalState
    
    var body: some View {
        ZStack {
            VStack {
                TopBackTitleBar(title: "我的作品")
                VStack {
                    Spacer()
                        .frame(height: 300)
                    Text("您还没有发布过作品")
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .font(.system(size: 14))
                        .padding(10)
                    Button("马上发布") {
                        
                    }
                    .font(.system(size: 15))
                    .padding(10)
                    .frame(width: 120)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .background(AppTheme.colors.surface2)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel)
                            .stroke(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel))
                    .scaleEffect(1)
                }
                Spacer()
            }
        }
        .onAppear {
            appGlobalState.currentView = "MyArticle"
        }
        .modifier(MyArticleRouter(
            subjects: state.routerSubject,
            intent: intent
        ))
    }
    
}

struct MyArticleView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        MyArticleView(container: MyArticleView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
