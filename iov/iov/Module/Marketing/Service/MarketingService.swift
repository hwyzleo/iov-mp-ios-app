//
//  MarketingService.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import Foundation

/// 购车营销业务服务协议
protocol MarketingServiceProtocol {
    func getMyVehicleList(completion: @escaping (Result<TspResponse<[MyVehicleVo]>, Error>) -> Void)
    func getValidVehicleSaleOrderList(completion: @escaping (Result<TspResponse<[VehicleSaleOrder]>, Error>) -> Void)
    func getWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<Wishlist>, Error>) -> Void)
    func createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void)
    func modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void)
    func getLicenseArea(completion: @escaping (Result<TspResponse<[LicenseArea]>, Error>) -> Void)
    func getDealership(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void)
    func getDeliveryCenter(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void)
    func getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String], completion: @escaping (Result<TspResponse<SelectedSaleModel>, Error>) -> Void)
    func getOrder(orderNo: String, completion: @escaping (Result<TspResponse<Order>, Error>) -> Void)
    func deleteWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation], completion: @escaping (Result<TspResponse<EarnestMoneyOrderResult>, Error>) -> Void)
    func initiatePayment(orderNo: String, paymentChannel: String, completion: @escaping (Result<TspResponse<InitiatePaymentResult>, Error>) -> Void)
    /// 发起购车合同签署（OTD-VSO-DSN-CR-014）
    func initiateContractSign(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void)
    /// 查询当前购车合同（OTD-VSO-DSN-CR-014）
    func getContract(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void)
    /// 重新发起支付（订单已失效，OTD-VSO-DSN-CR-005）
    func reopenPayment(orderNo: String, completion: @escaping (Result<TspResponse<ReopenPaymentResult>, Error>) -> Void)
    func getPayment(orderNo: String, paymentNo: String, completion: @escaping (Result<TspResponse<PaymentRecord>, Error>) -> Void)
    func listPayments(orderNo: String, completion: @escaping (Result<TspResponse<[PaymentRecord]>, Error>) -> Void)
    func downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String, completion: @escaping (Result<TspResponse<DownPaymentOrderResult>, Error>) -> Void)
    func cancelOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func requestRefund(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func getOrderTimeline(orderNo: String, completion: @escaping (Result<TspResponse<[OrderTimelineEvent]>, Error>) -> Void)
    func earnestMoneyToDownPayment(parameters: [String: Any], completion: @escaping (Result<TspResponse<EarnestToDownResponse>, Error>) -> Void)
    func lockOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func getSaleModelList(completion: @escaping (Result<TspResponse<[SaleModelMp]>, Error>) -> Void)
    func getPurchaseAgreements(saleModelCode: String, completion: @escaping (Result<TspResponse<[PurchaseAgreement]>, Error>) -> Void)
    func modifyConfig(orderNo: String, optionCodes: [String], completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func getConfigurator(saleModelCode: String, regionCode: String, completion: @escaping (Result<TspResponse<ConfiguratorResult>, Error>) -> Void)
    func getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String, completion: @escaping (Result<TspResponse<QuoteResult>, Error>) -> Void)
}

/// 真实的 TSP API 实现
class RealMarketingService: MarketingServiceProtocol {
    func getMyVehicleList(completion: @escaping (Result<TspResponse<[MyVehicleVo]>, Error>) -> Void) {
        TspApi.getMyVehicleList(completion: completion)
    }
    
    func getValidVehicleSaleOrderList(completion: @escaping (Result<TspResponse<[VehicleSaleOrder]>, Error>) -> Void) {
        TspApi.getValidVehicleSaleOrderList(completion: completion)
    }
    
    func getWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<Wishlist>, Error>) -> Void) {
        TspApi.getWishlist(wishlistId: wishlistId, completion: completion)
    }
    
    func createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        TspApi.createWishlist(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes, completion: completion)
    }
    
    func modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        TspApi.modifyWishlist(wishlistId: wishlistId, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes, completion: completion)
    }
    
    func getLicenseArea(completion: @escaping (Result<TspResponse<[LicenseArea]>, Error>) -> Void) {
        TspApi.getLicenseArea(completion: completion)
    }
    
    func getDealership(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        TspApi.getDealership(completion: completion)
    }
    
    func getDeliveryCenter(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        TspApi.getDeliveryCenter(completion: completion)
    }
    
    func getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String], completion: @escaping (Result<TspResponse<SelectedSaleModel>, Error>) -> Void) {
        TspApi.getSelectedSaleModel(saleModelCode: saleModelCode, orderNo: orderNo, saleModelConfigType: saleModelConfigType, completion: completion)
    }
    
    func getOrder(orderNo: String, completion: @escaping (Result<TspResponse<Order>, Error>) -> Void) {
        TspApi.getOrder(orderNo: orderNo, completion: completion)
    }
    
    func deleteWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspApi.deleteWishlist(wishlistId: wishlistId, completion: completion)
    }
    
    func earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation], completion: @escaping (Result<TspResponse<EarnestMoneyOrderResult>, Error>) -> Void) {
        TspApi.earnestMoneyOrder(
            saleModelCode: saleModelCode,
            modelCode: modelCode,
            variantCode: variantCode,
            orderNo: orderNo,
            optionCodes: optionCodes,
            licenseCityCode: licenseCityCode,
            agreementConfirmations: agreementConfirmations,
            completion: completion
        )
    }

    func initiatePayment(orderNo: String, paymentChannel: String, completion: @escaping (Result<TspResponse<InitiatePaymentResult>, Error>) -> Void) {
        TspApi.initiatePayment(orderNo: orderNo, paymentChannel: paymentChannel, completion: completion)
    }

    func initiateContractSign(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        TspApi.initiateContractSign(orderNo: orderNo, completion: completion)
    }

    func getContract(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        TspApi.getContract(orderNo: orderNo, completion: completion)
    }

    func reopenPayment(orderNo: String, completion: @escaping (Result<TspResponse<ReopenPaymentResult>, Error>) -> Void) {
        TspApi.reopenPayment(orderNo: orderNo, completion: completion)
    }

    func getPayment(orderNo: String, paymentNo: String, completion: @escaping (Result<TspResponse<PaymentRecord>, Error>) -> Void) {
        TspApi.getPayment(orderNo: orderNo, paymentNo: paymentNo, completion: completion)
    }

    func listPayments(orderNo: String, completion: @escaping (Result<TspResponse<[PaymentRecord]>, Error>) -> Void) {
        TspApi.listPayments(orderNo: orderNo, completion: completion)
    }
    
    func downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String, completion: @escaping (Result<TspResponse<DownPaymentOrderResult>, Error>) -> Void) {
        TspApi.downPaymentOrder(
            saleModelCode: saleModelCode,
            orderNo: orderNo,
            modelCode: modelCode,
            variantCode: variantCode,
            optionCodes: optionCodes,
            agreementConfirmations: agreementConfirmations,
            customerType: customerType,
            paymentMethod: paymentMethod,
            orderPersonType: orderPersonType,
            purchasePlan: purchasePlan,
            orderPersonName: orderPersonName,
            orderPersonIdType: orderPersonIdType,
            orderPersonIdNum: orderPersonIdNum,
            licenseCityCode: licenseCityCode,
            orderStoreCode: orderStoreCode,
            deliveryStoreCode: deliveryStoreCode,
            completion: completion
        )
    }
    
    func cancelOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspApi.cancelOrder(orderNo: orderNo, completion: completion)
    }

    func requestRefund(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspApi.requestRefund(orderNo: orderNo, completion: completion)
    }

    func getOrderTimeline(orderNo: String, completion: @escaping (Result<TspResponse<[OrderTimelineEvent]>, Error>) -> Void) {
        TspApi.getOrderTimeline(orderNo: orderNo, completion: completion)
    }
    
    func earnestMoneyToDownPayment(parameters: [String: Any], completion: @escaping (Result<TspResponse<EarnestToDownResponse>, Error>) -> Void) {
        TspApi.earnestMoneyToDownPayment(parameters: parameters, completion: completion)
    }
    
    func lockOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspApi.lockOrder(orderNo: orderNo, completion: completion)
    }
    
    func getSaleModelList(completion: @escaping (Result<TspResponse<[SaleModelMp]>, Error>) -> Void) {
        TspApi.getSaleModelList(completion: completion)
    }

    func getPurchaseAgreements(saleModelCode: String, completion: @escaping (Result<TspResponse<[PurchaseAgreement]>, Error>) -> Void) {
        TspApi.getPurchaseAgreements(saleModelCode: saleModelCode, completion: completion)
    }
    
    func modifyConfig(orderNo: String, optionCodes: [String], completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspApi.modifyConfig(orderNo: orderNo, optionCodes: optionCodes, completion: completion)
    }
    
    func getConfigurator(saleModelCode: String, regionCode: String, completion: @escaping (Result<TspResponse<ConfiguratorResult>, Error>) -> Void) {
        TspApi.getConfigurator(saleModelCode: saleModelCode, regionCode: regionCode, completion: completion)
    }
    
    func getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String, completion: @escaping (Result<TspResponse<QuoteResult>, Error>) -> Void) {
        TspApi.getQuote(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes, regionCode: regionCode, completion: completion)
    }
}

/// Mock 数据实现
class MockMarketingService: MarketingServiceProtocol {
    private func createMockResponse<T>(data: T?) -> TspResponse<T> {
        return TspResponse(code: "000000", message: "Success", ts: Int64(Date().timeIntervalSince1970 * 1000), data: data)
    }

    private func mockDelayedSuccess<T>(data: T?, completion: @escaping (Result<TspResponse<T>, Error>) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            let response = self.createMockResponse(data: data)
            DispatchQueue.main.async {
                completion(.success(response))
            }
        }
    }

    func getValidVehicleSaleOrderList(completion: @escaping (Result<TspResponse<[VehicleSaleOrder]>, Error>) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            let vehicles = VehicleManager.shared.getVehiclesForMock()
            var orderList: [VehicleSaleOrder] = []
            
            if vehicles.isEmpty {
                orderList = mockVehicleSaleOrderList()
            } else {
                for (id, po) in vehicles {
                    orderList.append(VehicleSaleOrder(orderNum: id, orderState: po.subState, displayName: po.displayName))
                }
            }
            
            let response = self.createMockResponse(data: orderList)
            DispatchQueue.main.async {
                completion(.success(response))
            }
        }
    }
    
func getMyVehicleList(completion: @escaping (Result<TspResponse<[MyVehicleVo]>, Error>) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5, execute: {
            let vehicles = VehicleManager.shared.getVehiclesForMock()
            var myVehicleList: [MyVehicleVo] = []
            
            if vehicles.isEmpty {
                myVehicleList = []
            } else {
                for (id, po) in vehicles {
                    let typeStr: String
                    switch po.type {
                    case .WISHLIST: typeStr = "WISHLIST"
                    case .ORDER: typeStr = "ORDER"
                    case .ACTIVATED: typeStr = "ACTIVATED"
                    }
                    myVehicleList.append(MyVehicleVo(
                        id: id,
                        type: typeStr,
                        displayName: po.displayName,
                        state: po.subState,
                        saleModelImages: nil,
                        totalPrice: nil,
                        saleModelDesc: nil,
                        vin: po.vin.isEmpty ? nil : po.vin
                    ))
                }
            }
            
            let response = self.createMockResponse(data: myVehicleList)
            DispatchQueue.main.async {
                completion(.success(response))
            }
        })
    }
    
    func getWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<Wishlist>, Error>) -> Void) {
        mockDelayedSuccess(data: mockWishlist(), completion: completion)
    }
    
    func createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        mockDelayedSuccess(data: "WL123456789", completion: completion)
    }
    
    func modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        mockDelayedSuccess(data: "WL123456789", completion: completion)
    }

    func getLicenseArea(completion: @escaping (Result<TspResponse<[LicenseArea]>, Error>) -> Void) {
        mockDelayedSuccess(data: mockLicenseArea(), completion: completion)
    }

    func getDealership(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        mockDelayedSuccess(data: mockDealership(), completion: completion)
    }

    func getDeliveryCenter(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        mockDelayedSuccess(data: mockDeliveryCenter(), completion: completion)
    }

    func getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String], completion: @escaping (Result<TspResponse<SelectedSaleModel>, Error>) -> Void) {
        mockDelayedSuccess(data: mockSelectedSaleModel(), completion: completion)
    }

    func getOrder(orderNo: String, completion: @escaping (Result<TspResponse<Order>, Error>) -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            var orderData = mockOrder()
            // 同步本地存储的状态
            if let vehicle = VehicleManager.shared.getVehiclesForMock()[orderNo] {
                orderData.orderNo = orderNo
                orderData.orderState = vehicle.subState
            }
            let response = self.createMockResponse(data: orderData)
            DispatchQueue.main.async {
                completion(.success(response))
            }
        }
    }

    func deleteWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        mockDelayedSuccess(data: nil, completion: completion)
    }

    func earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation], completion: @escaping (Result<TspResponse<EarnestMoneyOrderResult>, Error>) -> Void) {
        let mockResult = EarnestMoneyOrderResult(
            orderNo: "MOCK_ORDER_001",
            earnestMoneyAmount: 5000,
            paymentChannels: [
                PaymentChannelInfo(channelCode: "WECHAT", channelName: "微信支付", isDefault: true),
                PaymentChannelInfo(channelCode: "ALIPAY", channelName: "支付宝", isDefault: false),
                PaymentChannelInfo(channelCode: "UNION_PAY", channelName: "银联支付", isDefault: false)
            ],
            expireTime: Date().addingTimeInterval(900)
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func initiatePayment(orderNo: String, paymentChannel: String, completion: @escaping (Result<TspResponse<InitiatePaymentResult>, Error>) -> Void) {
        let mockResult = InitiatePaymentResult(
            paymentNo: "MOCK_PAYMENT_001",
            paymentChannel: paymentChannel,
            paymentAmount: 5000,
            paymentMerchant: "MOCK_MERCHANT",
            paymentReference: "MOCK_REF_001",
            paymentStatus: "PROCESSING",
            externalTradeNo: "MOCK-MOCK_PAYMENT_001",
            paymentStage: "EARNEST_MONEY",
            expireTime: Int64(Date().addingTimeInterval(900).timeIntervalSince1970 * 1000)
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func initiateContractSign(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        mockDelayedSuccess(data: mockContractInfo(signed: true), completion: completion)
    }

    func getContract(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        mockDelayedSuccess(data: mockContractInfo(signed: true), completion: completion)
    }

    private func mockContractInfo(signed: Bool) -> ContractInfo {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return ContractInfo(
            contractNo: "MOCK_CONTRACT_001",
            contractType: "VEHICLE_PURCHASE",
            contractStatus: signed ? "SIGNED" : "SIGNING",
            signNo: "MOCK_SIGN_001",
            signUrl: signed ? nil : "mock://esign/sign/SIGN_MOCK_001",
            fileUrl: "mock://esign/contract/MOCK_CONTRACT_001",
            generateTime: now,
            signTime: signed ? now : nil,
            effectiveTime: nil,
            invalidTime: nil,
            invalidReason: nil
        )
    }

    func reopenPayment(orderNo: String, completion: @escaping (Result<TspResponse<ReopenPaymentResult>, Error>) -> Void) {
        let mockResult = ReopenPaymentResult(
            orderNo: orderNo,
            orderState: 200,
            reopenCount: 1,
            expireTime: Int64(Date().addingTimeInterval(1800).timeIntervalSince1970 * 1000)
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func getPayment(orderNo: String, paymentNo: String, completion: @escaping (Result<TspResponse<PaymentRecord>, Error>) -> Void) {
        let mockResult = PaymentRecord(
            paymentNo: paymentNo,
            orderNo: orderNo,
            paymentStage: "EARNEST_MONEY",
            paymentChannel: "WECHAT",
            paymentAmount: 5000,
            paymentStatus: "PAID",
            externalTradeNo: "MOCK-\(paymentNo)",
            payTime: Int64(Date().timeIntervalSince1970 * 1000),
            expireTime: Int64(Date().addingTimeInterval(900).timeIntervalSince1970 * 1000),
            failReason: nil
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func listPayments(orderNo: String, completion: @escaping (Result<TspResponse<[PaymentRecord]>, Error>) -> Void) {
        mockDelayedSuccess(data: [], completion: completion)
    }

    func downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String, completion: @escaping (Result<TspResponse<DownPaymentOrderResult>, Error>) -> Void) {
        let mockResult = DownPaymentOrderResult(
            orderNo: "MOCK_ORDER_NUM",
            downPaymentAmount: 5000,
            paymentChannels: [
                PaymentChannelInfo(channelCode: "WECHAT", channelName: "微信支付", isDefault: true),
                PaymentChannelInfo(channelCode: "ALIPAY", channelName: "支付宝", isDefault: false)
            ],
            expireTime: Date().addingTimeInterval(900)
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func cancelOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        mockDelayedSuccess(data: nil, completion: completion)
    }

    func requestRefund(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        mockDelayedSuccess(data: nil, completion: completion)
    }

    func getOrderTimeline(orderNo: String, completion: @escaping (Result<TspResponse<[OrderTimelineEvent]>, Error>) -> Void) {
        mockDelayedSuccess(data: [], completion: completion)
    }

    func earnestMoneyToDownPayment(parameters: [String: Any], completion: @escaping (Result<TspResponse<EarnestToDownResponse>, Error>) -> Void) {
        let mockResult = EarnestToDownResponse(orderNo: parameters["orderNo"] as? String,
                                               orderType: "DOWN_PAYMENT",
                                               orderState: "310",
                                               supplementaryPayment: nil)
        mockDelayedSuccess(data: mockResult, completion: completion)
    }

    func lockOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        mockDelayedSuccess(data: nil, completion: completion)
    }

    func getSaleModelList(completion: @escaping (Result<TspResponse<[SaleModelMp]>, Error>) -> Void) {
        // 销售车型列表（含图片 / 视频媒体）不作 Mock：云端已提供真实接口，
        // 媒体渲染必须与 VSO 返回的 `images` / `video` / `video_cover` 一致（IOS-APP-DSN-CR-017）
        RealMarketingService().getSaleModelList(completion: completion)
    }

    func getPurchaseAgreements(saleModelCode: String, completion: @escaping (Result<TspResponse<[PurchaseAgreement]>, Error>) -> Void) {
        let agreements = [
            PurchaseAgreement(agreementId: "MOCK_AGREEMENT_001",
                              agreementCode: "VEHICLE_PURCHASE",
                              saleModelCode: saleModelCode,
                              versionNo: 1,
                              title: "购车协议",
                              intro: "Mock 购车协议",
                              detail: "Mock 购车协议内容",
                              agreementStatus: "active",
                              effectiveFrom: nil,
                              effectiveTo: nil)
        ]
        mockDelayedSuccess(data: agreements, completion: completion)
    }

    func modifyConfig(orderNo: String, optionCodes: [String], completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        mockDelayedSuccess(data: nil, completion: completion)
    }
    
    func getConfigurator(saleModelCode: String, regionCode: String, completion: @escaping (Result<TspResponse<ConfiguratorResult>, Error>) -> Void) {
        let mockResult = ConfiguratorResult(
            saleModelCode: saleModelCode,
            modelName: "Mock Model",
            models: [
                ConfiguratorResult.ModelItem(
                    modelCode: "MOCK_MODEL_001",
                    modelName: "Mock Model 1",
                    marketingImage: nil,
                    marketingCopy: nil,
                    sortWeight: 1,
                    variants: [
                        ConfiguratorResult.VariantItem(
                            variantCode: "MOCK_VARIANT_001",
                            variantName: "Mock Variant 1",
                            marketingImage: nil,
                            marketingCopy: nil,
                            sortWeight: 1,
                            variantPrice: 100000,
                            earnestMoneyPrice: 5000,
                            downPaymentPrice: 10000,
                            selectableFamilies: []
                        )
                    ]
                )
            ]
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }
    
    func getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String, completion: @escaping (Result<TspResponse<QuoteResult>, Error>) -> Void) {
        let mockResult = QuoteResult(
            configurationCode: "MOCK_CONFIG_001",
            variantPrice: 100000,
            optionTotalPrice: 0,
            totalPrice: 100000,
            optionBreakdown: []
        )
        mockDelayedSuccess(data: mockResult, completion: completion)
    }
}
