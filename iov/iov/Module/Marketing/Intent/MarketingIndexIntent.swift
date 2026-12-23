//
//  VehicleIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

class MarketingIndexIntent: MviIntentProtocol {
    private weak var modelAction: MarketingIndexModelActionProtocol?
    private weak var modelRouter: MarketingIndexModelRouterProtocol?
    /// 是否已完成一次首屏加载。已完成时再次进入（切 Tab 回来）只做静默刷新，
    /// 不再切 loading：否则内容视图会被 ProgressView 替掉，视频播放器被销毁并重新拉流（性能BUG修复）
    private var hasLoadedOnce = false

    init(model: MarketingIndexModelActionProtocol & MarketingIndexModelRouterProtocol) {
        self.modelAction = model
        self.modelRouter = model
    }

    func viewOnAppear() {
        if hasLoadedOnce {
            refresh()
            return
        }
        modelAction?.displayLoading()
        refresh()
    }

    /// 拉取首屏数据：先刷新名下车辆（供中间 Tab 切换），再加载销售车型列表展示购车页
    private func refresh() {
        if AppGlobalState.shared.isLogin {
            fetchMyVehicleListFirst()
        } else {
            fetchSaleModelList()
        }
    }

    private func fetchMyVehicleListFirst() {
        AppDependencies.shared.marketingService.getMyVehicleList { [weak self] (result: Result<TspResponse<[MyVehicleVo]>, Error>) in
            switch result {
            case .success(let res):
                if res.isSuccess, let resData = res.data {
                    // 刷新本地车辆数据：保证 hasVehicle() 能把中间 Tab 正确切到爱车页。
                    VehicleManager.shared.update(myVehicleList: resData)
                }
            case .failure:
                break
            }
            // 购车首页只做「购车」：无论名下是否有车/订单，都落到购车页（车型展示 + 立即订购）。
            self?.fetchSaleModelList()
        }
    }

    private func fetchSaleModelList() {
        AppDependencies.shared.marketingService.getSaleModelList { [weak self] result in
            switch result {
            case .success(let res):
                if res.isSuccess, let saleModelList = res.data, !saleModelList.isEmpty {
                    self?.hasLoadedOnce = true
                    self?.modelAction?.displaySaleModelList(saleModelList: saleModelList)
                    self?.modelAction?.displayNoOrder()
                } else {
                    self?.modelAction?.displayError(text: "获取车型列表失败")
                }
            case .failure(_):
                self?.modelAction?.displayError(text: "请求异常")
            }
        }
    }
}

extension MarketingIndexIntent: MarketingIndexIntentProtocol {
    func onTapSelectSaleModel(index: Int) {
        modelAction?.selectSaleModel(index: index)
    }

    func onTapModelConfig() {
        if AppGlobalState.shared.isLogin {
            guard let saleModel = modelAction?.getCurrentSaleModel() else { return }
            AppGlobalState.shared.parameters["saleModelCode"] = saleModel.saleModelCode
            AppRouter.shared.push(.marketing(.modelVariantSelection(saleModelCode: saleModel.saleModelCode)))
        } else {
            AppRouter.shared.push(.login)
        }
    }

    /// 点击「我的心愿单」入口：进入当前心愿单详情（详情页自带「立即订购」）。
    /// 心愿单为「购车配置草稿」，回看/下单统一从购车首页进入，不再以内联卡片呈现。
    func onTapWishlist() {
        guard let wishlistId = MarketingWishlistLookup.currentWishlistId() else { return }
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: wishlistId, initialView: .wishlist)))
    }
}
