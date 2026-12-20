//
//  AppRouter.swift
//  iov
//
//  Created by iov on 2026/6/3.
//

import SwiftUI
import Combine

/// 全局路由管理器
class AppRouter: ObservableObject {
    static let shared = AppRouter()
    
    @Published var path = NavigationPath()
    @Published var presentedItem: AppRoute?
    @Published var fullScreenItem: AppRoute?
    
    /// 与 `path` 同步的路由栈记录。
    /// `NavigationPath` 不支持下标访问，无法定位指定路由，因此平行维护一份类型化栈。
    private(set) var routeStack: [AppRoute] = []
    
    private init() {}
    
    /// push导航
    func push(_ route: AppRoute) {
        path.append(route)
        routeStack.append(route)
    }
    
    /// present弹窗
    func present(_ route: AppRoute) {
        presentedItem = route
    }
    
    /// fullScreen全屏弹窗
    func fullScreen(_ route: AppRoute) {
        fullScreenItem = route
    }
    
    /// 返回上一页
    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
        routeStack.removeLast()
    }
    
    /// 返回到根页面
    func popToRoot() {
        path = NavigationPath()
        routeStack.removeAll()
    }
    
    /// 返回到指定页面：若栈中存在该路由，弹出其上所有页面；否则等价 popToRoot。
    func popTo(_ route: AppRoute) {
        guard let index = routeStack.lastIndex(of: route) else {
            popToRoot()
            return
        }
        let removeCount = routeStack.count - 1 - index
        guard removeCount > 0 else { return }
        path.removeLast(removeCount)
        routeStack.removeLast(removeCount)
    }
    
    /// 系统导航返回手势 / 导航栏返回键会直接改 `path`（不经 `pop()`），需据此同步类型化栈。
    /// 仅在外部把栈变短时裁剪；自身 push/pop 已同步，此时为 no-op。
    func syncStackToPath() {
        let count = path.count
        guard routeStack.count > count else { return }
        routeStack.removeLast(routeStack.count - count)
    }
    
    /// 关闭present弹窗
    func dismiss() {
        presentedItem = nil
        fullScreenItem = nil
    }
}