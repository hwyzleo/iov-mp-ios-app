//
//  MallIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

protocol MallIntentProtocol: MviIntentProtocol {
    /// 页面出现（仅首次加载）
    func viewOnAppear()
    /// 下拉刷新
    func onRefresh()
    /// 切换频道
    func onSelectChannel(code: String)
    /// 选择类目（一级或二级 `categoryCode`）
    func onSelectCategory(code: String)
    /// 提交搜索
    func onSubmitSearch(text: String)
    /// 清空搜索
    func onClearSearch()
    /// 切换排序
    func onSelectSort(_ sort: MallProductSort)
    /// 加载更多（推荐位 / 商品列表）
    func onLoadMore()
    /// 点击商品
    func onTapProduct(id: String)
    /// 点击专题
    func onTapTopic(id: String)
    /// 点击轮播目标
    func onTapBanner(target: MallTargetViewState)
    /// 打开购物车（登录门禁在页面侧）
    func onTapCart()
    /// 打开我的订单（登录门禁在页面侧）
    func onTapOrders()
    /// 关闭非阻塞错误提示（不清空已加载内容）
    func onDismissError()
}
