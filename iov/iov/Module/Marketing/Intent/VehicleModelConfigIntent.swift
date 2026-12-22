//
//  VehicleIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

class VehicleModelConfigIntent: MviIntentProtocol {
    private weak var modelAction: VehicleModelConfigModelActionProtocol?
    private weak var modelRouter: VehicleModelConfigModelRouterProtocol?
    /// 路由携带的销售车型代码（优先于全局参数）
    private let routeSaleModelCode: String
    private let orderAPI: OrderAPI
    
    init(model: VehicleModelConfigModelActionProtocol & VehicleModelConfigModelRouterProtocol,
         saleModelCode: String = "",
         orderAPI: OrderAPI = AppDependencies.shared.orderAPI) {
        self.modelAction = model
        self.modelRouter = model
        self.routeSaleModelCode = saleModelCode
        self.orderAPI = orderAPI
    }
    
    func viewOnAppear() {
        modelAction?.displayLoading()
        var backCount = 0
        if let count = AppGlobalState.shared.parameters["backCount"] as? Int {
            backCount = count
        }
        if backCount > 0 {
            AppGlobalState.shared.parameters["backCount"] = backCount - 1
            AppRouter.shared.pop()
        } else {
            let mode = AppGlobalState.shared.parameters["modifyConfigMode"] as? String ?? "wishlist"
            
            let saleCode = syncSaleModelCode()
            guard !saleCode.isEmpty else {
                self.modelAction?.displayError(text: "销售车型代码不能为空")
                return
            }
            
            // Check if variant data is pre-fetched from ModelVariantSelectionPage
            if let selectableFamilies = AppGlobalState.shared.parameters["selectedVariantSelectableFamilies"] as? [ConfiguratorResult.SelectableFamily] {
                loadFromPreselectedVariant(saleCode: saleCode, selectableFamilies: selectableFamilies, mode: mode)
            } else if mode == "order" {
                loadOrderConfig(saleCode: saleCode)
            } else {
                loadWishlistConfig(saleCode: saleCode)
            }
        }
    }
    
    /// 以路由携带的车型代码为准；仅在值发生变化时写回全局参数
    /// （在 onAppear 阶段调用，属于合法时机，不会触发“视图更新期间发布变更”）
    private func syncSaleModelCode() -> String {
        let current = AppGlobalState.shared.parameters["saleModelCode"] as? String ?? ""
        guard !routeSaleModelCode.isEmpty, routeSaleModelCode != current else { return current }
        AppGlobalState.shared.parameters["saleModelCode"] = routeSaleModelCode
        return routeSaleModelCode
    }
    
    private func loadFromPreselectedVariant(saleCode: String, selectableFamilies: [ConfiguratorResult.SelectableFamily], mode: String) {
        let featureRanges = convertSelectableFamiliesToFeatureCodeRanges(selectableFamilies)
        let basePrice = AppGlobalState.shared.parameters["selectedVariantPrice"] as? Decimal ?? 0
        modelAction?.updateFeatureRanges(saleCode: saleCode, featureRanges: featureRanges, basePrice: basePrice)
        
        // 从AppGlobalState获取并显示车型和版本信息
        let modelName = AppGlobalState.shared.parameters["selectedModelName"] as? String ?? ""
        let variantName = AppGlobalState.shared.parameters["selectedVariantName"] as? String ?? ""
        modelAction?.updateModelInfo(modelMarketingName: modelName, variantMarketingName: variantName)
        
        if mode == "order" {
            if let saleModelConfigType = AppGlobalState.shared.parameters["saleModelConfigType"] as? [String: String] {
                for range in featureRanges {
                    if let featureCode = saleModelConfigType[range.familyCode],
                       let feature = range.featureDetails.first(where: { $0.featureCode == featureCode }) {
                        self.modelAction?.selectFeature(familyCode: range.familyCode, feature: feature)
                    }
                }
            }
        } else {
            if let wishlistId = MarketingWishlistLookup.currentWishlistId() {
                Task { @MainActor in
                    let result = await orderAPI.getWishlist(wishlistId: wishlistId)
                    switch result {
                    case .success(let res):
                        if let wishlist = res.data {
                            // 根据新的Wishlist结构选择配置
                            // 需要根据optionCodes来选择对应的配置项
                            for range in featureRanges {
                                for option in range.featureDetails {
                                    if wishlist.optionCodes.contains(option.featureCode) {
                                        self.modelAction?.selectFeature(familyCode: range.familyCode, feature: option)
                                    }
                                }
                            }
                        }
                    case .failure(_):
                        self.modelAction?.displayError(text: "请求异常")
                    }
                }
            }
        }
    }
    
    private func convertSelectableFamiliesToFeatureCodeRanges(_ families: [ConfiguratorResult.SelectableFamily]) -> [FeatureCodeRangeVo] {
        return families.map { family in
            let featureDetails = family.options.map { option in
                FeatureCodeDetailVo(
                    featureCode: option.optionCode,
                    featureName: option.optionName,
                    featurePrice: option.price,
                    featureImage: nonEmptyImageURLs([option.image]),
                    featureDesc: option.marketingCopy,
                    featureParam: nil,
                    enable: option.saleStatus == "active",
                    sort: 0
                )
            }
            
            return FeatureCodeRangeVo(
                familyCode: family.optionFamilyCode,
                familyName: family.optionFamilyName,
                familyPrice: 0,
                familyImage: nonEmptyImageURLs([family.marketingImage]),
                familyDesc: family.marketingDesc,
                familyParam: nil,
                enable: true,
                sort: family.sortWeight ?? 0,
                featureDetails: featureDetails
            )
        }
    }
    
    private func loadOrderConfig(saleCode: String) {
        let regionCode = AppGlobalState.shared.parameters["licenseCityCode"] as? String ?? ""
        ServiceContainer.marketingService.getConfigurator(saleModelCode: saleCode, regionCode: regionCode) { (result: Result<TspResponse<ConfiguratorResult>, Error>) in
            switch result {
            case .success(let res):
                if let configurator = res.data {
                    let featureRanges = self.convertToFeatureCodeRanges(configurator)
                    let basePrice = AppGlobalState.shared.parameters["selectedVariantPrice"] as? Decimal ?? 0
                    self.modelAction?.updateFeatureRanges(saleCode: saleCode, featureRanges: featureRanges, basePrice: basePrice)
                    
                    if let saleModelConfigType = AppGlobalState.shared.parameters["saleModelConfigType"] as? [String: String] {
                        for range in featureRanges {
                            if let featureCode = saleModelConfigType[range.familyCode],
                               let feature = range.featureDetails.first(where: { $0.featureCode == featureCode }) {
                                self.modelAction?.selectFeature(familyCode: range.familyCode, feature: feature)
                            }
                        }
                    }
                }
            case .failure(_):
                self.modelAction?.displayError(text: "请求异常")
            }
        }
    }
    
    private func loadWishlistConfig(saleCode: String) {
        let regionCode = AppGlobalState.shared.parameters["licenseCityCode"] as? String ?? ""
        ServiceContainer.marketingService.getConfigurator(saleModelCode: saleCode, regionCode: regionCode) { (result: Result<TspResponse<ConfiguratorResult>, Error>) in
            switch result {
            case .success(let res):
                if let configurator = res.data {
                    let featureRanges = self.convertToFeatureCodeRanges(configurator)
                    let basePrice = AppGlobalState.shared.parameters["selectedVariantPrice"] as? Decimal ?? 0
                    self.modelAction?.updateFeatureRanges(saleCode: saleCode, featureRanges: featureRanges, basePrice: basePrice)
                    
                    if let wishlistId = MarketingWishlistLookup.currentWishlistId() {
                        Task { @MainActor in
                            let result = await self.orderAPI.getWishlist(wishlistId: wishlistId)
                            switch result {
                            case .success(let res):
                                if let wishlist = res.data {
                                    // 保存心愿单的modelCode和variantCode到AppGlobalState
                                    AppGlobalState.shared.parameters["selectedModelCode"] = wishlist.modelCode
                                    AppGlobalState.shared.parameters["selectedVariantCode"] = wishlist.variantCode
                                    
                                    // 更新车型和版本信息
                                    self.modelAction?.updateModelInfo(
                                        modelMarketingName: wishlist.modelMarketingName ?? "",
                                        variantMarketingName: wishlist.variantMarketingName ?? ""
                                    )
                                    
                                    // 根据新的Wishlist结构选择配置
                                    for range in featureRanges {
                                        for option in range.featureDetails {
                                            if wishlist.optionCodes.contains(option.featureCode) {
                                                self.modelAction?.selectFeature(familyCode: range.familyCode, feature: option)
                                            }
                                        }
                                    }
                                }
                            case .failure(_):
                                self.modelAction?.displayError(text: "请求异常")
                            }
                        }
                    }
                }
            case .failure(_):
                self.modelAction?.displayError(text: "请求异常")
            }
        }
    }
    

    
    /// 将ConfiguratorResult转换为[FeatureCodeRangeVo]
    private func convertToFeatureCodeRanges(_ configurator: ConfiguratorResult) -> [FeatureCodeRangeVo] {
        guard let firstModel = configurator.models.first,
              let firstVariant = firstModel.variants.first else {
            return []
        }
        
        return firstVariant.selectableFamilies.map { family in
            let featureDetails = family.options.map { option in
                FeatureCodeDetailVo(
                    featureCode: option.optionCode,
                    featureName: option.optionName,
                    featurePrice: option.price,
                    featureImage: nonEmptyImageURLs([option.image]),
                    featureDesc: option.marketingCopy,
                    featureParam: nil,
                    enable: option.saleStatus == "ON_SALE",
                    sort: 0
                )
            }
            
            return FeatureCodeRangeVo(
                familyCode: family.optionFamilyCode,
                familyName: family.optionFamilyName,
                familyPrice: 0,
                familyImage: nonEmptyImageURLs([family.marketingImage]),
                familyDesc: family.marketingDesc,
                familyParam: nil,
                enable: true,
                sort: family.sortWeight ?? 0,
                featureDetails: featureDetails
            )
        }
    }
}

extension VehicleModelConfigIntent: VehicleModelConfigIntentProtocol {
    func onTapFeature(familyCode: String, feature: FeatureCodeDetailVo) {
        modelAction?.selectFeature(familyCode: familyCode, feature: feature)
    }
    
    func onTapSaveWishlist() {
        let mode = AppGlobalState.shared.parameters["modifyConfigMode"] as? String ?? "wishlist"
        
        if mode == "order" {
            saveOrderConfig()
        } else {
            saveWishlist()
        }
    }
    
    private func saveOrderConfig() {
        guard let modelState = modelAction as? VehicleModelConfigModelStateProtocol else { return }
        guard let orderNo = AppGlobalState.shared.parameters["modifyConfigOrderNo"] as? String else { return }
        
        let selections = modelState.selections
        
        var optionCodes: [String] = []
        for (familyCode, feature) in selections {
            if familyCode != "MODEL" && familyCode != "VARIANT" {
                optionCodes.append(feature.featureCode)
            }
        }
        
        ServiceContainer.marketingService.modifyConfig(
            orderNo: orderNo,
            optionCodes: optionCodes
        ) { [weak self] result in
            switch result {
            case .success(let res):
                if res.isSuccess {
                    AppGlobalState.shared.backRefresh = true
                    AppGlobalState.shared.parameters["modifyConfigMode"] = nil
                    AppGlobalState.shared.parameters["modifyConfigOrderNo"] = nil
                    AppGlobalState.shared.parameters["saleModelConfigType"] = nil
                    DispatchQueue.main.async {
                        AppRouter.shared.pop()
                    }
                } else {
                    self?.modelAction?.displayError(text: res.message ?? "请求异常")
                }
            case .failure(_):
                self?.modelAction?.displayError(text: "请求异常")
            }
        }
    }
    
    private func saveWishlist() {
        guard let modelState = modelAction as? VehicleModelConfigModelStateProtocol else { return }
        
        let saleModelCode = modelState.saleCode
        let selections = modelState.selections
        
        // 从AppGlobalState中获取modelCode和variantCode（在ModelVariantSelectionPage选择时已保存）
        guard let modelCode = AppGlobalState.shared.parameters["selectedModelCode"] as? String, !modelCode.isEmpty else {
            self.modelAction?.displayError(text: "请先选择车型")
            return
        }
        guard let variantCode = AppGlobalState.shared.parameters["selectedVariantCode"] as? String, !variantCode.isEmpty else {
            self.modelAction?.displayError(text: "请先选择变体")
            return
        }
        
        // 提取optionCodes（排除MODEL和VARIANT相关的配置）
        var optionCodes: [String] = []
        for (familyCode, feature) in selections {
            // 只收集选项配置，不包含车型和变体
            if familyCode != "MODEL" && familyCode != "VARIANT" {
                optionCodes.append(feature.featureCode)
            }
        }
        
        // 只有当前选中车辆确实是心愿单时才走修改；订单/已交付车辆一律走新建（否则会拿订单号改心愿单 → 201011）
        let currentId = MarketingWishlistLookup.currentWishlistId()
        
        if let wishlistId = currentId {
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let result = await self.orderAPI.modifyWishlist(wishlistId: wishlistId, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes)
                switch result {
                case .success(let res):
                    if res.isSuccess {
                        AppGlobalState.shared.backRefresh = true
                        AppGlobalState.shared.parameters["orderDetailView"] = "WISHLIST"
                        DispatchQueue.main.async {
                            AppRouter.shared.popToRoot()
                        }
                    } else {
                        self.modelAction?.displayError(text: res.message ?? "请求异常")
                    }
                case .failure(_):
                    self.modelAction?.displayError(text: "请求异常")
                }
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let result = await self.orderAPI.createWishlist(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes)
                switch result {
                case .success(let res):
                    if res.isSuccess {
                        let modelName = selections.first(where: { $0.key == "MODEL" })?.value.featureName ?? ""
                        VehicleManager.shared.add(seed: VehicleSeed(orderNum: res.data!, type: .WISHLIST, displayName: modelName))
                        VehicleManager.shared.setCurrentVehicleId(id: res.data!)
                        AppGlobalState.shared.backRefresh = true
                        AppGlobalState.shared.parameters["orderDetailView"] = "WISHLIST"
                        DispatchQueue.main.async {
                            AppRouter.shared.popToRoot()
                        }
                    } else {
                        self.modelAction?.displayError(text: res.message ?? "请求异常")
                    }
                case .failure(_):
                    self.modelAction?.displayError(text: "请求异常")
                }
            }
        }
    }
    
    func onTapOrder() {
        guard let modelState = modelAction as? VehicleModelConfigModelStateProtocol else { return }
        
        let saleCode = modelState.saleCode
        let selections = modelState.selections
        
        var saleModelConfigType: [String: String] = [:]
        var optionCodes: [String] = []
        for (familyCode, feature) in selections {
            saleModelConfigType[familyCode] = feature.featureCode
            if familyCode != "MODEL" && familyCode != "VARIANT" {
                optionCodes.append(feature.featureCode)
            }
        }
        
        AppGlobalState.shared.parameters["lastView"] = "MODEL_CONFIG"
        AppGlobalState.shared.parameters["orderDetailView"] = "ORDER"
        AppGlobalState.shared.parameters["saleModelCode"] = saleCode
        AppGlobalState.shared.parameters["saleModelConfigType"] = saleModelConfigType
        AppGlobalState.shared.parameters["optionCodes"] = optionCodes
        
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: "")))
    }
    
    func onTapReselectModel() {
        // 清除已选择的车型和版本信息
        AppGlobalState.shared.parameters["selectedModelCode"] = nil
        AppGlobalState.shared.parameters["selectedVariantCode"] = nil
        AppGlobalState.shared.parameters["selectedVariantSelectableFamilies"] = nil
        AppGlobalState.shared.parameters["selectedVariantPrice"] = nil
        
        // 获取当前的saleModelCode
        let saleModelCode = AppGlobalState.shared.parameters["saleModelCode"] as? String ?? ""
        
        // 导航到车型版本选择页面
        AppRouter.shared.push(.marketing(.modelVariantSelection(saleModelCode: saleModelCode)))
    }
}
