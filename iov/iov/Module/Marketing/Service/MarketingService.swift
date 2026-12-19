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
