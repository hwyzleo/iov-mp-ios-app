//
//  MySettingAccountBindingView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MySettingAccountBindingView: View {
    @StateObject var container: MviContainer<MySettingAccountBindingIntentProtocol, MySettingAccountBindingModelStateProtocol>
    private var intent: MySettingAccountBindingIntentProtocol { container.intent }
    private var state: MySettingAccountBindingModelStateProtocol { container.model }
    
    var body: some View {
        ZStack {
            switch state.contentState {
            case .loading:
                LoadingTip()
            case .content:
                Content(intent: intent, state: state)
            case let .error(text):
                ErrorTip(text: text)
            }
        }
        .onAppear(perform: intent.viewOnAppear)
    }
}

// MARK: - Views

private extension MySettingAccountBindingView {
    
    private struct Content: View {
        let intent: MySettingAccountBindingIntentProtocol
        let state: MySettingAccountBindingModelStateProtocol
        @EnvironmentObject var appGlobalState: AppGlobalState
        @State private var isToggleOn = false
        
        var body: some View {
            VStack {
                TopBackTitleBar(title: "账号绑定")
                Spacer()
                    .frame(height: 20)
                VStack(alignment: .leading) {
                    Text("系统账号")
                    VStack(alignment: .leading) {
                        HStack {
                            Image("phone")
                                .resizable()
                                .frame(width: 20, height: 20)
                            Text("手机账号")
                                .font(.system(size: 14))
                            Spacer()
                            Text("13917288107")
                                .font(.system(size: 14))
                        }
                        .padding(.top, 20)
                        .padding(.bottom, 30)
                        .contentShape(Rectangle())
                    }
                    .modifier(BottomLineModifier())
                    Spacer()
                        .frame(height: 30)
                    Text("社交账号")
                    VStack(alignment: .leading) {
                        HStack {
                            Toggle(isOn: $isToggleOn) {
                                HStack {
                                    // 微信/Apple 使用品牌图标（Login 目录既有资产），与文字语义一致
                                    Image("black_weixin")
                                        .resizable()
                                        .renderingMode(.template)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .frame(width: 20, height: 20)
                                    Text("微信")
                                        .font(.system(size: 14))
                                }
                            }
                        }
                        .padding(.top, 20)
                        .padding(.bottom, 30)
                        .contentShape(Rectangle())
                    }
                    .modifier(BottomLineModifier())
                    VStack(alignment: .leading) {
                        HStack {
                            Toggle(isOn: $isToggleOn) {
                                HStack {
                                    Image("black_apple")
                                        .resizable()
                                        .renderingMode(.template)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .frame(width: 20, height: 20)
                                    Text("Apple")
                                        .font(.system(size: 14))
                                }
                            }
                        }
                        .padding(.top, 20)
                        .padding(.bottom, 30)
                        .contentShape(Rectangle())
                    }
                    .modifier(BottomLineModifier())
                }
                .padding(20)
                Spacer()
            }
            .onAppear {
            }
        }
    }
    
}


struct MySettingAccountBindingView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        MySettingAccountBindingView(container: MySettingAccountBindingView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
