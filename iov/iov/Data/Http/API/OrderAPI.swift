//
//  OrderAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// VSO 购车域端点（IOS-APP-DSN-CR-036）
enum OrderEndpoint: APIEndpoint {
    case getMyVehicleList
    case getSaleModelList
    case getPurchaseAgreements(saleModelCode: String)
    case getValidVehicleSaleOrderList
    case getFeatureCodeRanges(saleCode: String)
    case createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String])
    case modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String])
    case getWishlist(wishlistId: String)
    case deleteWishlist(wishlistId: String)
    case getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String])
    case getLicenseArea
    case getConfigurator(saleModelCode: String, regionCode: String)
    case getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String)
    case getDealershipList(serviceType: String, provinceCode: String?, cityCode: String?, countyCode: String?, requestLon: String?, requestLat: String?)
    case earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation])
    case initiatePayment(orderNo: String, paymentChannel: String)
    case initiateContractSign(orderNo: String)
    case getContract(orderNo: String)
    case reopenPayment(orderNo: String)
    case getPayment(orderNo: String, paymentNo: String)
    case listPayments(orderNo: String)
    case downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String)
    case getOrder(orderNo: String)
    case cancelOrder(orderNo: String)
    case getOrderTimeline(orderNo: String)
    case requestRefund(orderNo: String)
    case earnestMoneyToDownPayment(parameters: [String: Any])
    case lockOrder(orderNo: String)
    case modifyConfig(orderNo: String, optionCodes: [String])

    var path: String {
        switch self {
        case .getMyVehicleList:
            return "/api/mobile/vso/v1/myVehicleList"
        case .getSaleModelList:
            return "/api/mobile/saleModel/v1"
        case let .getPurchaseAgreements(saleModelCode):
            return "/api/mobile/saleModel/v1/purchaseAgreements/" + saleModelCode
        case .getValidVehicleSaleOrderList:
            return "/api/mobile/vso/v1/order"
        case let .getFeatureCodeRanges(saleCode):
            return "/api/mobile/saleModel/v1/" + saleCode + "/featureCodeRanges"
        case .createWishlist:
            return "/api/mobile/vso/v1/wishlist/action/create"
        case .modifyWishlist:
            return "/api/mobile/vso/v1/wishlist/action/modify"
        case let .getWishlist(wishlistId):
            return "/api/mobile/vso/v1/wishlist/" + wishlistId
        case .deleteWishlist:
            return "/api/mobile/vso/v1/wishlist/action/delete"
        case .getSelectedSaleModel:
            return "/api/mobile/saleModel/v1/selectedSaleModel"
        case .getLicenseArea:
            return "/api/mobile/saleModel/v1/licenseArea"
        case let .getConfigurator(saleModelCode, _):
            return "/api/mobile/saleModel/v1/" + saleModelCode + "/configurator"
        case .getQuote:
            return "/api/mobile/saleModel/v1/quote"
        case .getDealershipList:
            return "/api/mobile/vso/v1/dealership/list"
        case .earnestMoneyOrder:
            return "/api/mobile/vso/v1/action/earnestMoneyOrder"
        case .initiatePayment:
            return "/api/mobile/vso/v1/action/initiatePayment"
        case .initiateContractSign:
            return "/api/mobile/vso/v1/order/action/initiateContractSign"
        case let .getContract(orderNo):
            return "/api/mobile/vso/v1/order/" + orderNo + "/contract"
        case .reopenPayment:
            return "/api/mobile/vso/v1/order/action/reopenForPayment"
        case let .getPayment(orderNo, paymentNo):
            return "/api/mobile/vso/v1/order/" + orderNo + "/payment/" + paymentNo
        case let .listPayments(orderNo):
            return "/api/mobile/vso/v1/order/" + orderNo + "/payments"
        case .downPaymentOrder:
            return "/api/mobile/vso/v1/action/downPaymentOrder"
        case let .getOrder(orderNo):
            return "/api/mobile/vso/v1/order/" + orderNo
        case .cancelOrder:
            return "/api/mobile/vso/v1/order/action/cancel"
        case let .getOrderTimeline(orderNo):
            return "/api/mobile/vso/v1/order/" + orderNo + "/timeline"
        case .requestRefund:
            return "/api/mobile/vso/v1/order/action/requestRefund"
        case .earnestMoneyToDownPayment:
            return "/api/mobile/vso/v1/order/action/earnestMoneyToDownPayment"
        case .lockOrder:
            return "/api/mobile/vso/v1/order/action/lock"
        case .modifyConfig:
            return "/api/mobile/vso/v1/order/action/modifyConfig"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .getMyVehicleList, .getSaleModelList, .getPurchaseAgreements, .getValidVehicleSaleOrderList,
             .getFeatureCodeRanges, .getWishlist, .getLicenseArea, .getConfigurator,
             .getDealershipList, .getContract, .getPayment, .listPayments, .getOrder,
             .getOrderTimeline:
            return .get
        default:
            return .post
        }
    }

    var parameters: Parameters {
        switch self {
        case .getMyVehicleList, .getSaleModelList, .getPurchaseAgreements, .getFeatureCodeRanges,
             .getWishlist, .getLicenseArea, .getContract, .getPayment, .listPayments,
             .getOrder, .getOrderTimeline:
            return [:]
        case .getValidVehicleSaleOrderList:
            return ["type": "valid"]
        case let .createWishlist(saleModelCode, modelCode, variantCode, optionCodes):
            return ["saleModelCode": saleModelCode,
                    "modelCode": modelCode,
                    "variantCode": variantCode,
                    "optionCodes": optionCodes]
        case let .modifyWishlist(wishlistId, modelCode, variantCode, optionCodes):
            return ["wishlistId": wishlistId,
                    "modelCode": modelCode,
                    "variantCode": variantCode,
                    "optionCodes": optionCodes]
        case let .deleteWishlist(wishlistId):
            return ["wishlistId": wishlistId]
        case let .getSelectedSaleModel(saleModelCode, orderNo, saleModelConfigType):
            var parameters: [String: Any] = [
                "saleModelCode": saleModelCode,
                "saleModelConfigType": saleModelConfigType
            ]
            if let orderNo = orderNo {
                parameters["orderNo"] = orderNo
            }
            return parameters
        case let .getConfigurator(_, regionCode):
            return ["regionCode": regionCode]
        case let .getQuote(saleModelCode, modelCode, variantCode, optionCodes, regionCode):
            let cmd = GetQuoteCmd(saleModelCode: saleModelCode,
                                  modelCode: modelCode,
                                  variantCode: variantCode,
                                  optionCodes: optionCodes,
                                  regionCode: regionCode)
            return TspManager.model2Dic(cmd) ?? [:]
        case let .getDealershipList(serviceType, provinceCode, cityCode, countyCode, requestLon, requestLat):
            var parameters: [String: Any] = ["serviceType": serviceType]
            if let provinceCode = provinceCode {
                parameters["provinceCode"] = provinceCode
            }
            if let cityCode = cityCode {
                parameters["cityCode"] = cityCode
            }
            if let countyCode = countyCode {
                parameters["countyCode"] = countyCode
            }
            if let requestLon = requestLon {
                parameters["requestLon"] = requestLon
            }
            if let requestLat = requestLat {
                parameters["requestLat"] = requestLat
            }
            return parameters
        case let .earnestMoneyOrder(saleModelCode, modelCode, variantCode, orderNo, optionCodes, licenseCityCode, agreementConfirmations):
            var parameters: [String: Any] = [
                "saleModelCode": saleModelCode,
                "modelCode": modelCode,
                "variantCode": variantCode,
                "optionCodes": optionCodes,
                "licenseCityCode": licenseCityCode,
                "agreementConfirmations": agreementConfirmations.map { ["agreementCode": $0.agreementCode, "versionNo": $0.versionNo] }
            ]
            if let orderNo = orderNo {
                parameters["orderNo"] = orderNo
            }
            return parameters
        case let .initiatePayment(orderNo, paymentChannel):
            return ["orderNo": orderNo, "paymentChannel": paymentChannel]
        case let .initiateContractSign(orderNo):
            return ["orderNo": orderNo]
        case let .reopenPayment(orderNo):
            return ["orderNo": orderNo]
        case let .downPaymentOrder(saleModelCode, orderNo, modelCode, variantCode, optionCodes, agreementConfirmations, customerType, paymentMethod, orderPersonType, purchasePlan, orderPersonName, orderPersonIdType, orderPersonIdNum, licenseCityCode, orderStoreCode, deliveryStoreCode):
            var parameters: [String: Any] = [
                "saleModelCode": saleModelCode,
                "modelCode": modelCode,
                "variantCode": variantCode,
                "optionCodes": optionCodes,
                "agreementConfirmations": agreementConfirmations.map { ["agreementCode": $0.agreementCode, "versionNo": $0.versionNo] },
                "customerType": customerType,
                "paymentMethod": paymentMethod,
                "orderPersonType": orderPersonType,
                "purchasePlan": purchasePlan,
                "orderPersonName": orderPersonName,
                "orderPersonIdType": orderPersonIdType,
                "orderPersonIdNum": orderPersonIdNum,
                "licenseCityCode": licenseCityCode,
                "orderStoreCode": orderStoreCode,
                "deliveryStoreCode": deliveryStoreCode
            ]
            if !orderNo.isEmpty {
                parameters["orderNo"] = orderNo
            }
            return parameters
        case let .cancelOrder(orderNo):
            return ["orderNo": orderNo]
        case let .requestRefund(orderNo):
            return ["orderNo": orderNo]
        case let .earnestMoneyToDownPayment(parameters):
            return parameters
        case let .lockOrder(orderNo):
            return ["orderNo": orderNo]
        case let .modifyConfig(orderNo, optionCodes):
            return ["orderNo": orderNo, "optionCodes": optionCodes]
        }
    }
}

/// VSO 购车域 API 客户端（31 个接口）
struct OrderAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 获取我的车辆列表（合并心愿单和订单）
    func getMyVehicleList() async -> Result<TspResponse<[MyVehicleVo]>, Error> {
        await client.request(OrderEndpoint.getMyVehicleList, as: TspResponse<[MyVehicleVo]>.self)
    }

    func getSaleModelList() async -> Result<TspResponse<[SaleModelMp]>, Error> {
        await client.request(OrderEndpoint.getSaleModelList, as: TspResponse<[SaleModelMp]>.self)
    }

    /// 获取销售车型当前生效购车协议
    func getPurchaseAgreements(saleModelCode: String) async -> Result<TspResponse<[PurchaseAgreement]>, Error> {
        await client.request(OrderEndpoint.getPurchaseAgreements(saleModelCode: saleModelCode),
                          as: TspResponse<[PurchaseAgreement]>.self)
    }

    /// 获取订单列表
    func getValidVehicleSaleOrderList() async -> Result<TspResponse<[VehicleSaleOrder]>, Error> {
        await client.request(OrderEndpoint.getValidVehicleSaleOrderList, as: TspResponse<[VehicleSaleOrder]>.self)
    }

    /// 获取销售车型特征值范围列表（动态配置模式）
    func getFeatureCodeRanges(saleCode: String) async -> Result<TspResponse<[FeatureCodeRangeVo]>, Error> {
        await client.request(OrderEndpoint.getFeatureCodeRanges(saleCode: saleCode),
                          as: TspResponse<[FeatureCodeRangeVo]>.self)
    }

    /// 创建心愿单（新配置模式）
    func createWishlist(saleModelCode: String,
                        modelCode: String,
                        variantCode: String,
                        optionCodes: [String]) async -> Result<TspResponse<String>, Error> {
        await client.request(OrderEndpoint.createWishlist(saleModelCode: saleModelCode,
                                                       modelCode: modelCode,
                                                       variantCode: variantCode,
                                                       optionCodes: optionCodes),
                          as: TspResponse<String>.self)
    }

    /// 修改心愿单（新配置模式）
    func modifyWishlist(wishlistId: String,
                        modelCode: String,
                        variantCode: String,
                        optionCodes: [String]) async -> Result<TspResponse<String>, Error> {
        await client.request(OrderEndpoint.modifyWishlist(wishlistId: wishlistId,
                                                       modelCode: modelCode,
                                                       variantCode: variantCode,
                                                       optionCodes: optionCodes),
                          as: TspResponse<String>.self)
    }

    /// 获取心愿单详情
    func getWishlist(wishlistId: String) async -> Result<TspResponse<Wishlist>, Error> {
        await client.request(OrderEndpoint.getWishlist(wishlistId: wishlistId), as: TspResponse<Wishlist>.self)
    }

    /// 删除心愿单
    func deleteWishlist(wishlistId: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(OrderEndpoint.deleteWishlist(wishlistId: wishlistId), as: TspResponse<NoReply>.self)
    }

    /// 获取已选择的销售车型及配置
    func getSelectedSaleModel(saleModelCode: String,
                              orderNo: String?,
                              saleModelConfigType: [String: String]) async -> Result<TspResponse<SelectedSaleModel>, Error> {
        await client.request(OrderEndpoint.getSelectedSaleModel(saleModelCode: saleModelCode,
                                                             orderNo: orderNo,
                                                             saleModelConfigType: saleModelConfigType),
                          as: TspResponse<SelectedSaleModel>.self)
    }

    /// 获取上牌区域
    func getLicenseArea() async -> Result<TspResponse<[LicenseArea]>, Error> {
        await client.request(OrderEndpoint.getLicenseArea, as: TspResponse<[LicenseArea]>.self)
    }

    /// 获取选配器数据
    func getConfigurator(saleModelCode: String, regionCode: String) async -> Result<TspResponse<ConfiguratorResult>, Error> {
        await client.request(OrderEndpoint.getConfigurator(saleModelCode: saleModelCode, regionCode: regionCode),
                          as: TspResponse<ConfiguratorResult>.self)
    }

    /// 获取实时报价
    func getQuote(saleModelCode: String,
                  modelCode: String,
                  variantCode: String,
                  optionCodes: [String],
                  regionCode: String) async -> Result<TspResponse<QuoteResult>, Error> {
        await client.request(OrderEndpoint.getQuote(saleModelCode: saleModelCode,
                                                 modelCode: modelCode,
                                                 variantCode: variantCode,
                                                 optionCodes: optionCodes,
                                                 regionCode: regionCode),
                          as: TspResponse<QuoteResult>.self)
    }

    /// 获取销售门店
    /// 门店接口已由 OTD-VSO 统一封装（OTD-VSO-DSN-CR-008），不再直连 EDD-ORG 的 Mobile 路由
    func getDealership() async -> Result<TspResponse<[Dealership]>, Error> {
        await getDealershipList(serviceType: "S")
    }

    /// 获取交付中心
    func getDeliveryCenter() async -> Result<TspResponse<[Dealership]>, Error> {
        await getDealershipList(serviceType: "D")
    }

    /// 获取销售/交付门店选项
    ///
    /// GET /api/mobile/vso/v1/dealership/list
    /// - serviceType 仅支持 S（销售门店）/ D（交付中心）
    /// - provinceCode / cityCode / countyCode / requestLon / requestLat 为可选过滤条件，由 VSO 透传 EDD-ORG
    /// - 响应字段固定为 code / name / address / distance（distance 可能为 null）
    func getDealershipList(serviceType: String,
                           provinceCode: String? = nil,
                           cityCode: String? = nil,
                           countyCode: String? = nil,
                           requestLon: String? = nil,
                           requestLat: String? = nil) async -> Result<TspResponse<[Dealership]>, Error> {
        await client.request(OrderEndpoint.getDealershipList(serviceType: serviceType,
                                                          provinceCode: provinceCode,
                                                          cityCode: cityCode,
                                                          countyCode: countyCode,
                                                          requestLon: requestLon,
                                                          requestLat: requestLat),
                          as: TspResponse<[Dealership]>.self)
    }

    /// 意向金下订单
    func earnestMoneyOrder(saleModelCode: String,
                           modelCode: String,
                           variantCode: String,
                           orderNo: String?,
                           optionCodes: [String],
                           licenseCityCode: String,
                           agreementConfirmations: [AgreementConfirmation]) async -> Result<TspResponse<EarnestMoneyOrderResult>, Error> {
        await client.request(OrderEndpoint.earnestMoneyOrder(saleModelCode: saleModelCode,
                                                          modelCode: modelCode,
                                                          variantCode: variantCode,
                                                          orderNo: orderNo,
                                                          optionCodes: optionCodes,
                                                          licenseCityCode: licenseCityCode,
                                                          agreementConfirmations: agreementConfirmations),
                          as: TspResponse<EarnestMoneyOrderResult>.self)
    }

    /// 发起支付
    func initiatePayment(orderNo: String, paymentChannel: String) async -> Result<TspResponse<InitiatePaymentResult>, Error> {
        await client.request(OrderEndpoint.initiatePayment(orderNo: orderNo, paymentChannel: paymentChannel),
                          as: TspResponse<InitiatePaymentResult>.self)
    }

    /// 发起购车合同签署（OTD-VSO-DSN-CR-014）
    ///
    /// POST /api/mobile/vso/v1/order/action/initiateContractSign
    /// - 账号只取登录态；服务端要求本人 + PREPARE_DELIVER(600) + full_payment
    /// - 重复发起幂等：SIGNING 复用 signNo，SIGNED/EFFECTIVE 返回当前事实
    func initiateContractSign(orderNo: String) async -> Result<TspResponse<ContractInfo>, Error> {
        await client.request(OrderEndpoint.initiateContractSign(orderNo: orderNo),
                          as: TspResponse<ContractInfo>.self)
    }

    /// 查询当前购车合同（OTD-VSO-DSN-CR-014）
    ///
    /// GET /api/mobile/vso/v1/order/{orderNo}/contract
    /// - 无合同时业务码 201061（视为未签署，不是错误）
    /// - signUrl 仅 SIGNING 时返回
    func getContract(orderNo: String) async -> Result<TspResponse<ContractInfo>, Error> {
        await client.request(OrderEndpoint.getContract(orderNo: orderNo), as: TspResponse<ContractInfo>.self)
    }

    /// 重新发起支付（订单已失效，OTD-VSO-DSN-CR-005）
    func reopenPayment(orderNo: String) async -> Result<TspResponse<ReopenPaymentResult>, Error> {
        await client.request(OrderEndpoint.reopenPayment(orderNo: orderNo),
                          as: TspResponse<ReopenPaymentResult>.self)
    }

    /// 查询支付单
    func getPayment(orderNo: String, paymentNo: String) async -> Result<TspResponse<PaymentRecord>, Error> {
        await client.request(OrderEndpoint.getPayment(orderNo: orderNo, paymentNo: paymentNo),
                          as: TspResponse<PaymentRecord>.self)
    }

    /// 查询订单支付记录
    func listPayments(orderNo: String) async -> Result<TspResponse<[PaymentRecord]>, Error> {
        await client.request(OrderEndpoint.listPayments(orderNo: orderNo), as: TspResponse<[PaymentRecord]>.self)
    }

    /// 定金下订单
    func downPaymentOrder(saleModelCode: String,
                          orderNo: String,
                          modelCode: String,
                          variantCode: String,
                          optionCodes: [String],
                          agreementConfirmations: [AgreementConfirmation],
                          customerType: String,
                          paymentMethod: String,
                          orderPersonType: Int,
                          purchasePlan: Int,
                          orderPersonName: String,
                          orderPersonIdType: Int,
                          orderPersonIdNum: String,
                          licenseCityCode: String,
                          orderStoreCode: String,
                          deliveryStoreCode: String) async -> Result<TspResponse<DownPaymentOrderResult>, Error> {
        await client.request(OrderEndpoint.downPaymentOrder(saleModelCode: saleModelCode,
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
                                                         deliveryStoreCode: deliveryStoreCode),
                          as: TspResponse<DownPaymentOrderResult>.self)
    }

    /// 获取订单详情
    func getOrder(orderNo: String) async -> Result<TspResponse<Order>, Error> {
        await client.request(OrderEndpoint.getOrder(orderNo: orderNo), as: TspResponse<Order>.self)
    }

    /// 取消订单
    func cancelOrder(orderNo: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(OrderEndpoint.cancelOrder(orderNo: orderNo), as: TspResponse<NoReply>.self)
    }

    /// 查询订单时间线
    func getOrderTimeline(orderNo: String) async -> Result<TspResponse<[OrderTimelineEvent]>, Error> {
        await client.request(OrderEndpoint.getOrderTimeline(orderNo: orderNo),
                          as: TspResponse<[OrderTimelineEvent]>.self)
    }

    /// 申请退款
    func requestRefund(orderNo: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(OrderEndpoint.requestRefund(orderNo: orderNo), as: TspResponse<NoReply>.self)
    }

    /// 意向金转定金
    func earnestMoneyToDownPayment(parameters: [String: Any]) async -> Result<TspResponse<EarnestToDownResponse>, Error> {
        await client.request(OrderEndpoint.earnestMoneyToDownPayment(parameters: parameters),
                          as: TspResponse<EarnestToDownResponse>.self)
    }

    /// 锁定订单
    func lockOrder(orderNo: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(OrderEndpoint.lockOrder(orderNo: orderNo), as: TspResponse<NoReply>.self)
    }

    /// 修改订单配置
    func modifyConfig(orderNo: String, optionCodes: [String]) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(OrderEndpoint.modifyConfig(orderNo: orderNo, optionCodes: optionCodes),
                          as: TspResponse<NoReply>.self)
    }
}
