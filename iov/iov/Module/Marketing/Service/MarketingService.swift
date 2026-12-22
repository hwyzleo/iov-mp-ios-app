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

/// 真实的 TSP API 实现（经注入的 OrderAPI 访问购车域）
class RealMarketingService: MarketingServiceProtocol {

    private let api: OrderAPI

    init(api: OrderAPI = AppDependencies.shared.orderAPI) {
        self.api = api
    }

    func getMyVehicleList(completion: @escaping (Result<TspResponse<[MyVehicleVo]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getMyVehicleList())
    }
    }
    
    func getValidVehicleSaleOrderList(completion: @escaping (Result<TspResponse<[VehicleSaleOrder]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getValidVehicleSaleOrderList())
    }
    }
    
    func getWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<Wishlist>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getWishlist(wishlistId: wishlistId))
    }
    }
    
    func createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.createWishlist(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes))
    }
    }
    
    func modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.modifyWishlist(wishlistId: wishlistId, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes))
    }
    }
    
    func getLicenseArea(completion: @escaping (Result<TspResponse<[LicenseArea]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getLicenseArea())
    }
    }
    
    func getDealership(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getDealership())
    }
    }
    
    func getDeliveryCenter(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getDeliveryCenter())
    }
    }
    
    func getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String], completion: @escaping (Result<TspResponse<SelectedSaleModel>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getSelectedSaleModel(saleModelCode: saleModelCode, orderNo: orderNo, saleModelConfigType: saleModelConfigType))
    }
    }
    
    func getOrder(orderNo: String, completion: @escaping (Result<TspResponse<Order>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getOrder(orderNo: orderNo))
    }
    }
    
    func deleteWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.deleteWishlist(wishlistId: wishlistId))
    }
    }
    
    func earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation], completion: @escaping (Result<TspResponse<EarnestMoneyOrderResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.earnestMoneyOrder(
            saleModelCode: saleModelCode,
            modelCode: modelCode,
            variantCode: variantCode,
            orderNo: orderNo,
            optionCodes: optionCodes,
            licenseCityCode: licenseCityCode,
            agreementConfirmations: agreementConfirmations
        ))
    }
    }

    func initiatePayment(orderNo: String, paymentChannel: String, completion: @escaping (Result<TspResponse<InitiatePaymentResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.initiatePayment(orderNo: orderNo, paymentChannel: paymentChannel))
    }
    }

    func initiateContractSign(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.initiateContractSign(orderNo: orderNo))
    }
    }

    func getContract(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getContract(orderNo: orderNo))
    }
    }

    func reopenPayment(orderNo: String, completion: @escaping (Result<TspResponse<ReopenPaymentResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.reopenPayment(orderNo: orderNo))
    }
    }

    func getPayment(orderNo: String, paymentNo: String, completion: @escaping (Result<TspResponse<PaymentRecord>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getPayment(orderNo: orderNo, paymentNo: paymentNo))
    }
    }

    func listPayments(orderNo: String, completion: @escaping (Result<TspResponse<[PaymentRecord]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.listPayments(orderNo: orderNo))
    }
    }
    
    func downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String, completion: @escaping (Result<TspResponse<DownPaymentOrderResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.downPaymentOrder(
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
            deliveryStoreCode: deliveryStoreCode
        ))
    }
    }
    
    func cancelOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.cancelOrder(orderNo: orderNo))
    }
    }

    func requestRefund(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.requestRefund(orderNo: orderNo))
    }
    }

    func getOrderTimeline(orderNo: String, completion: @escaping (Result<TspResponse<[OrderTimelineEvent]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getOrderTimeline(orderNo: orderNo))
    }
    }
    
    func earnestMoneyToDownPayment(parameters: [String: Any], completion: @escaping (Result<TspResponse<EarnestToDownResponse>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.earnestMoneyToDownPayment(parameters: parameters))
    }
    }
    
    func lockOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.lockOrder(orderNo: orderNo))
    }
    }
    
    func getSaleModelList(completion: @escaping (Result<TspResponse<[SaleModelMp]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getSaleModelList())
    }
    }

    func getPurchaseAgreements(saleModelCode: String, completion: @escaping (Result<TspResponse<[PurchaseAgreement]>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getPurchaseAgreements(saleModelCode: saleModelCode))
    }
    }
    
    func modifyConfig(orderNo: String, optionCodes: [String], completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.modifyConfig(orderNo: orderNo, optionCodes: optionCodes))
    }
    }
    
    func getConfigurator(saleModelCode: String, regionCode: String, completion: @escaping (Result<TspResponse<ConfiguratorResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getConfigurator(saleModelCode: saleModelCode, regionCode: regionCode))
    }
    }
    
    func getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String, completion: @escaping (Result<TspResponse<QuoteResult>, Error>) -> Void) {
        Task { @MainActor in
        completion(await api.getQuote(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes, regionCode: regionCode))
    }
    }
}
