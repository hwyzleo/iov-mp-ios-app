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
    /// 需要读卡片当前展示的车辆（`currentVehicleId` / `currentVehicleType`），
    /// 以保证“动作作用的那台车”与“页面展示的那台车”一致
    private var modelState: MarketingIndexModelStateProtocol?
    /// 是否已完成一次首屏加载。已完成时再次进入（切 Tab 回来）只做静默刷新，
    /// 不再切 loading：否则内容视图会被 ProgressView 替掉，视频播放器被销毁并重新拉流（性能BUG修复）
    private var hasLoadedOnce = false
    
    init(model: MarketingIndexModelActionProtocol & MarketingIndexModelRouterProtocol) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model as? MarketingIndexModelStateProtocol
    }
    
    func viewOnAppear() {
        if hasLoadedOnce {
            refresh()
            return
        }
        modelAction?.displayLoading()
        refresh()
    }
    
    /// 拉取首屏数据（登录态先取车辆列表，未登录直接取车型列表）
    private func refresh() {
        if AppGlobalState.shared.isLogin {
            fetchMyVehicleListFirst()
        } else {
            fetchSaleModelList()
        }
    }
    
    private func fetchMyVehicleListFirst() {
        ServiceContainer.marketingService.getMyVehicleList { [weak self] (result: Result<TspResponse<[MyVehicleVo]>, Error>) in
            switch result {
            case .success(let res):
                if res.isSuccess {
                    guard let resData = res.data else {
                        self?.modelAction?.displayError(text: "数据异常")
                        return
                    }
                    VehicleManager.shared.update(myVehicleList: resData)
                    
                    if resData.isEmpty {
                        self?.fetchSaleModelList()
                        return
                    }
                    
                    if let vehicle = resData.first {
                        self?.hasLoadedOnce = true
                        self?.modelAction?.displayMyVehicle(vehicle: vehicle)
                    } else {
                        self?.fetchSaleModelList()
                    }
                } else {
                    self?.modelAction?.displayError(text: res.message ?? "请求异常")
                }
            case .failure(_):
                self?.modelAction?.displayError(text: "请求异常")
            }
        }
    }
    
    private func fetchSaleModelList() {
        ServiceContainer.marketingService.getSaleModelList { [weak self] result in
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
    /// 点击「立即订购」
    ///
    /// 语义修正（IOS-APP-DSN-CR-029 后续缺陷修复）：
    /// 1. 只有**心愿单**才用心愿单配置进入下单页；订单/已交付车辆一律直接回到购车页面；
    /// 2. 取数 id 用**卡片展示的那台车**（`currentVehicleId`），不再用 `getCurrentVehicleId()`
    ///    （后者优先选中已激活车辆，会拿订单号去请求 `/wishlist/{id}` → 201011）；
    /// 3. 任何失败（无数据 / 心愿单不存在 / 网络）不再停在「请求异常」，而是落到购车页面。
    func onTapOrder() {
        guard let wishlistId = displayedWishlistId() else {
            // 非心愿单（已是订单/已交付车辆）：进入购车页面
            onTapBuyNewVehicle()
            return
        }
        modelAction?.displayLoading()
        ServiceContainer.marketingService.getWishlist(wishlistId: wishlistId) { [weak self] (result: Result<TspResponse<Wishlist>, Error>) in
            switch result {
            case .success(let res):
                guard res.isSuccess, let wishlist = res.data else {
                    self?.fallbackToBuyPage(message: res.message)
                    return
                }

                // 从 optionDetails 重建 saleModelConfigType 字典
                var featureCodes: [String: String] = [:]
                if let optionDetails = wishlist.optionDetails {
                    for option in optionDetails {
                        featureCodes[option.optionFamilyCode] = option.optionCode
                    }
                }

                AppGlobalState.shared.parameters["saleModelCode"] = wishlist.saleModelCode
                AppGlobalState.shared.parameters["saleModelConfigType"] = featureCodes
                AppGlobalState.shared.parameters["orderDetailView"] = "ORDER"
                AppGlobalState.shared.parameters["lastView"] = "MARKETING_INDEX"
                DispatchQueue.main.async {
                    AppRouter.shared.push(.marketing(.orderDetail(orderNo: "")))
                }
            case .failure(_):
                self?.fallbackToBuyPage(message: nil)
            }
        }
    }

    /// 回到购车页面（车型展示 + 立即订购）：心愿单不可用或已经是订单/车辆时的统一落点
    func onTapBuyNewVehicle() {
        AppGlobalState.shared.parameters["saleModelConfigType"] = nil
        AppGlobalState.shared.parameters["optionCodes"] = nil
        fetchSaleModelList()
    }

    func onTapWishlistDetail() {
        guard let wishlistId = displayedWishlistId() else {
            // 不是心愿单却出现「心愿单详情」入口：不得用订单号去查心愿单，直接回到购车页面
            onTapBuyNewVehicle()
            return
        }
        AppGlobalState.shared.parameters["orderDetailView"] = "WISHLIST"
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: wishlistId)))
    }

    /// 卡片上展示的那台车，且只有心愿单才返回 id
    private func displayedWishlistId() -> String? {
        guard let state = modelState,
              MarketingIndexCardMode.resolve(state.currentVehicleType).isWishlist,
              let id = state.currentVehicleId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !id.isEmpty else {
            return nil
        }
        return id
    }

    /// 心愿单不可用：提示后落到购车页面（不把用户留在错误页，也不静默失败）
    private func fallbackToBuyPage(message: String?) {
        if let text = message?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            SafeLog.log("心愿单不可用，已返回购车页面：\(text)")
        }
        onTapBuyNewVehicle()
    }
    func onTapOrderDetail(orderState: OrderState) {
        switch orderState {
        case .WISHLIST:
            break
        case .EARNEST_MONEY_UNPAID:
            AppGlobalState.shared.parameters["orderDetailView"] = "EARNEST_MONEY_UNPAID"
        case .EARNEST_MONEY_PAID:
            AppGlobalState.shared.parameters["orderDetailView"] = "EARNEST_MONEY_PAID"
        case .DOWN_PAYMENT_UNPAID:
            AppGlobalState.shared.parameters["orderDetailView"] = "DOWN_PAYMENT_UNPAID"
        case .DOWN_PAYMENT_PAID:
            AppGlobalState.shared.parameters["orderDetailView"] = "DOWN_PAYMENT_PAID"
        case .ARRANGE_PRODUCTION:
            AppGlobalState.shared.parameters["orderDetailView"] = "ARRANGE_PRODUCTION"
        case .ALLOCATION_VEHICLE, .SHIPPING_APPLY:
            AppGlobalState.shared.parameters["orderDetailView"] = "ALLOCATION_VEHICLE"
        case .PREPARE_TRANSPORT, .TRANSPORTING:
            AppGlobalState.shared.parameters["orderDetailView"] = "PREPARE_TRANSPORT"
        case .PREPARE_DELIVER:
            AppGlobalState.shared.parameters["orderDetailView"] = "PREPARE_DELIVER"
        case .FINAL_PAYMENT_PAID:
            AppGlobalState.shared.parameters["orderDetailView"] = "FINAL_PAYMENT_PAID"
        case .INVOICED:
            AppGlobalState.shared.parameters["orderDetailView"] = "INVOICED"
        case .DELIVERED, .COMPLETED:
            AppGlobalState.shared.parameters["orderDetailView"] = "DELIVERED"
        case .EXPIRED, .CANCEL, .CLOSED:
            // 终态：进入只读失效视图（可重新支付），不再进入待支付页
            AppGlobalState.shared.parameters["orderDetailView"] = "INVALID"
        }
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: "")))
    }
    func onTapPayOrder(orderPaymentPhase: Int, paymentAmount: Decimal, paymentChannel: String) {
        guard let orderNo = VehicleManager.shared.getCurrentVehicleId() else { return }
        modelAction?.displayLoading()

        // 后端仅支持意向金/定金两个支付阶段；尾款走详情页入口（OTD-VSO-DSN-CR-014），
        // 不再做任何本地状态推进（OTD-VSO-DSN-CR-016 已删除 700 激活态）
        guard orderPaymentPhase == 1 || orderPaymentPhase == 2 else {
            return
        }

        let stage: PaymentStageValue = orderPaymentPhase == 1 ? .earnestMoney : .downPayment
        PaymentFlowService.shared.pay(orderNo: orderNo, stage: stage, paymentChannel: paymentChannel) { [weak self] result in
            switch result {
            case .success:
                let nextSubState = orderPaymentPhase == 1 ? 210 : 310
                VehicleManager.shared.updateSubState(id: orderNo, subState: nextSubState)
                if let vehicle = VehicleManager.shared.getCurrentVehicle(), vehicle.type == .WISHLIST {
                    VehicleManager.shared.add(seed: VehicleSeed(orderNum: orderNo, type: .ORDER, subState: nextSubState, displayName: vehicle.displayName))
                }
                AppGlobalState.shared.needRefresh = true
                self?.viewOnAppear()
            case .failure(let error):
                self?.modelAction?.displayError(text: error.localizedDescription)
            }
        }
    }
    /// 重新发起支付（订单已失效，OTD-VSO-DSN-CR-005）
    /// 先调用云端恢复接口，成功后按意向金阶段发起支付
    func onTapReopenPayment() {
        guard let orderNo = VehicleManager.shared.getCurrentVehicleId() else { return }
        modelAction?.displayLoading()
        PaymentFlowService.shared.reopenPayment(orderNo: orderNo) { [weak self] result in
            switch result {
            case .success(let reopened):
                AppGlobalState.shared.parameters["reopenCount"] = reopened.reopenCount
                self?.onTapPayOrder(orderPaymentPhase: 1, paymentAmount: 0, paymentChannel: "ALIPAY")
            case .failure(let error):
                self?.viewOnAppear()
                self?.modelAction?.displayError(text: error.localizedDescription)
            }
        }
    }

    func onTapCancelOrder() {
        if let orderNo = VehicleManager.shared.getCurrentVehicleId() {
            modelAction?.displayLoading()
            ServiceContainer.marketingService.cancelOrder(orderNo: orderNo) { [weak self] (result: Result<TspResponse<NoReply>, Error>) in
                switch result {
                case .success(let res):
                    if res.isSuccess {
                        VehicleManager.shared.delete(orderNum: orderNo)
                        self?.viewOnAppear()
                    } else {
                        self?.modelAction?.displayError(text: res.message ?? "请求异常")
                    }
                case .failure(_):
                    self?.modelAction?.displayError(text: "请求异常")
                }
            }
        }
    }
    func onTapEarnestMoneyToDownPayment() {
        if let orderNo = VehicleManager.shared.getCurrentVehicleId() {
            modelAction?.displayLoading()
            let parameters: [String: Any] = ["orderNo": orderNo]
            ServiceContainer.marketingService.earnestMoneyToDownPayment(parameters: parameters) { [weak self] (result: Result<TspResponse<EarnestToDownResponse>, Error>) in
                switch result {
                case .success(let res):
                    if res.isSuccess {
                        self?.viewOnAppear()
                    } else {
                        self?.modelAction?.displayError(text: res.message ?? "请求异常")
                    }
                case .failure(_):
                    self?.modelAction?.displayError(text: "请求异常")
                }
            }
        }
    }
    func onTapLockOrder() {
        if let orderNo = VehicleManager.shared.getCurrentVehicleId() {
            modelAction?.displayLoading()
            ServiceContainer.marketingService.lockOrder(orderNo: orderNo) { [weak self] (result: Result<TspResponse<NoReply>, Error>) in
                switch result {
                case .success(let res):
                    if res.isSuccess {
                        // 更新本地状态为：安排生产
                        VehicleManager.shared.updateSubState(id: orderNo, subState: 400)
                        self?.viewOnAppear()
                    } else {
                        self?.modelAction?.displayError(text: res.message ?? "请求异常")
                    }
                case .failure(_):
                    self?.modelAction?.displayError(text: "请求异常")
                }
            }
        }
    }
}
