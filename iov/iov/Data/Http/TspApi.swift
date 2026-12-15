//
//  TspApi.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation
import UIKit
import Alamofire

/// TSP接口
class TspApi {
    
    
    
    /// 发送手机号登录验证码
    static func sendMobileVerifyCode(countryRegionCode: String, mobile: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        
        let request = SendMobileCodeRequest(mobile: mobile, countryCode: countryRegionCode)
        let parameters = TspManager.model2Dic(request) ?? [:]
        NetworkManager.shared.requestPost(path: AppGlobalState.shared.tspUrl + "/api/mobile/auth/v1/sms/send", parameters: parameters, headers: tspHeaders) { result in
            switch result {
            case let .success(data):
                let parseResult: Result<TspResponse<NoReply>, Error> = TspManager.parseData(data)
                completion(parseResult)
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }
    
    /// 手机号验证码登录
    static func mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String, completion: @escaping (Result<TspResponse<LoginResponse>, Error>) -> Void) {
        let langCode = AppGlobalState.shared.serverLanguageCode
        let request = MobileLoginRequest(mobile: mobile, countryCode: countryRegionCode, code: verifyCode, deviceInfo: DeviceInfo(deviceName: UIDevice.current.name, deviceFingerprint: UIDevice.current.identifierForVendor?.uuidString, language: langCode))
        let parameters = TspManager.model2Dic(request) ?? [:]
        NetworkManager.shared.requestPost(path: AppGlobalState.shared.tspUrl + "/api/mobile/auth/v1/login/mobile", parameters: parameters, headers: tspHeaders) { result in
            switch result {
            case let .success(data):
                let parseResult: Result<TspResponse<LoginResponse>, Error> = TspManager.parseData(data)
                completion(parseResult)
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }
    
    /// 刷新访问令牌
    /// 刷新请求只携带 Refresh Token 请求体与公共请求头，不携带 Authorization（IOS-APP-DSN-CR-001 §6.3）
    static func refreshToken(refreshToken: String, completion: @escaping (Result<TspResponse<LoginResponse>, Error>) -> Void) {
        let parameters: Parameters = ["refreshToken": refreshToken]
        SafeLog.log("request refresh token:", SafeLog.redacted(parameters: parameters), SafeLog.redacted(headers: tspBaseHeaders))
        NetworkManager.shared.requestPost(path: AppGlobalState.shared.tspUrl + "/api/mobile/auth/v1/token/refresh", parameters: parameters, headers: tspBaseHeaders) { result in
            switch result {
            case let .success(data):
                let parseResult: Result<TspResponse<LoginResponse>, Error> = TspManager.parseData(data)
                completion(parseResult)
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }
    
    /// 退出登录
    static func logout(completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/auth/v1/logout", parameters: [:]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 切换语言
    static func changeLanguage(language: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/auth/v1/device/language", parameters: ["language": language]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 获取有效车辆销售订单列表
    /// 获取我的车辆列表（合并心愿单和订单）
    static func getMyVehicleList(completion: @escaping (Result<TspResponse<[MyVehicleVo]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/myVehicleList", parameters: [:]) { (result: Result<TspResponse<[MyVehicleVo]>, Error>) in
            completion(result)
        }
    }
    
    static func getSaleModelList(completion: @escaping (Result<TspResponse<[SaleModelMp]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/saleModel/v1", parameters: [:]) { (result: Result<TspResponse<[SaleModelMp]>, Error>) in
            completion(result)
        }
    }

    /// 获取销售车型当前生效购车协议
    static func getPurchaseAgreements(saleModelCode: String, completion: @escaping (Result<TspResponse<[PurchaseAgreement]>, Error>) -> Void) {
        let path = "/api/mobile/saleModel/v1/purchaseAgreements/" + saleModelCode
        TspManager.requestGet(path: path, parameters: [:]) { (result: Result<TspResponse<[PurchaseAgreement]>, Error>) in
            completion(result)
        }
    }
    
    /// 获取订单列表
    static func getValidVehicleSaleOrderList(completion: @escaping (Result<TspResponse<[VehicleSaleOrder]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/order", parameters: ["type":"valid"]) { (result: Result<TspResponse<[VehicleSaleOrder]>, Error>) in
            completion(result)
        }
    }
    
    /// 获取销售车型特征值范围列表（动态配置模式）
    static func getFeatureCodeRanges(saleCode: String, completion: @escaping (Result<TspResponse<[FeatureCodeRangeVo]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/saleModel/v1/" + saleCode + "/featureCodeRanges", parameters: [:]) { (result: Result<TspResponse<[FeatureCodeRangeVo]>, Error>) in
            completion(result)
        }
    }
    
    /// 创建心愿单（新配置模式）
    static func createWishlist(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/wishlist/action/create", parameters: ["saleModelCode":saleModelCode,"modelCode":modelCode,"variantCode":variantCode,"optionCodes":optionCodes]) { (result: Result<TspResponse<String>, Error>) in
            completion(result)
        }
    }
    
    /// 修改心愿单（新配置模式）
    static func modifyWishlist(wishlistId: String, modelCode: String, variantCode: String, optionCodes: [String], completion: @escaping (Result<TspResponse<String>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/wishlist/action/modify", parameters: ["wishlistId": wishlistId,"modelCode":modelCode,"variantCode":variantCode,"optionCodes":optionCodes]) { (result: Result<TspResponse<String>, Error>) in
            completion(result)
        }
    }
    
    /// 获取心愿单详情
    static func getWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<Wishlist>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/wishlist/" + wishlistId, parameters: [:]) { (result: Result<TspResponse<Wishlist>, Error>) in
            completion(result)
        }
    }
    
    /// 删除心愿单
    static func deleteWishlist(wishlistId: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/wishlist/action/delete", parameters: ["wishlistId":wishlistId]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 获取已选择的销售车型及配置
    static func getSelectedSaleModel(saleModelCode: String, orderNo: String?, saleModelConfigType: [String: String], completion: @escaping (Result<TspResponse<SelectedSaleModel>, Error>) -> Void) {
        var parameters: [String: Any] = [
            "saleModelCode": saleModelCode,
            "saleModelConfigType": saleModelConfigType
        ]
        if let orderNo = orderNo {
            parameters["orderNo"] = orderNo
        }
        TspManager.requestPost(path: "/api/mobile/saleModel/v1/selectedSaleModel", parameters: parameters) { (result: Result<TspResponse<SelectedSaleModel>, Error>) in
            completion(result)
        }
    }
    
    /// 获取上牌区域
    static func getLicenseArea(completion: @escaping (Result<TspResponse<[LicenseArea]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/saleModel/v1/licenseArea", parameters: [:]) { (result: Result<TspResponse<[LicenseArea]>, Error>) in
            completion(result)
        }
    }
    
    /// 获取选配器数据
    static func getConfigurator(saleModelCode: String, regionCode: String, completion: @escaping (Result<TspResponse<ConfiguratorResult>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/saleModel/v1/" + saleModelCode + "/configurator", parameters: ["regionCode": regionCode]) { (result: Result<TspResponse<ConfiguratorResult>, Error>) in
            completion(result)
        }
    }
    
    /// 获取实时报价
    static func getQuote(saleModelCode: String, modelCode: String, variantCode: String, optionCodes: [String], regionCode: String, completion: @escaping (Result<TspResponse<QuoteResult>, Error>) -> Void) {
        let cmd = GetQuoteCmd(saleModelCode: saleModelCode, modelCode: modelCode, variantCode: variantCode, optionCodes: optionCodes, regionCode: regionCode)
        let parameters = TspManager.model2Dic(cmd) ?? [:]
        TspManager.requestPost(path: "/api/mobile/saleModel/v1/quote", parameters: parameters) { (result: Result<TspResponse<QuoteResult>, Error>) in
            completion(result)
        }
    }
    
    /// 获取销售门店
    /// 门店接口已由 OTD-VSO 统一封装（OTD-VSO-DSN-CR-008），不再直连 EDD-ORG 的 Mobile 路由
    static func getDealership(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        getDealershipList(serviceType: "S", completion: completion)
    }
    
    /// 获取交付中心
    static func getDeliveryCenter(completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
        getDealershipList(serviceType: "D", completion: completion)
    }
    
    /// 获取销售/交付门店选项
    ///
    /// GET /api/mobile/vso/v1/dealership/list
    /// - serviceType 仅支持 S（销售门店）/ D（交付中心）
    /// - provinceCode / cityCode / countyCode / requestLon / requestLat 为可选过滤条件，由 VSO 透传 EDD-ORG
    /// - 响应字段固定为 code / name / address / distance（distance 可能为 null）
    private static func getDealershipList(serviceType: String,
                                          provinceCode: String? = nil,
                                          cityCode: String? = nil,
                                          countyCode: String? = nil,
                                          requestLon: String? = nil,
                                          requestLat: String? = nil,
                                          completion: @escaping (Result<TspResponse<[Dealership]>, Error>) -> Void) {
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
        TspManager.requestGet(path: "/api/mobile/vso/v1/dealership/list", parameters: parameters) { (result: Result<TspResponse<[Dealership]>, Error>) in
            completion(result)
        }
    }
    
    /// 意向金下订单
    static func earnestMoneyOrder(saleModelCode: String, modelCode: String, variantCode: String, orderNo: String?, optionCodes: [String], licenseCityCode: String, agreementConfirmations: [AgreementConfirmation], completion: @escaping (Result<TspResponse<EarnestMoneyOrderResult>, Error>) -> Void) {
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
        TspManager.requestPost(path: "/api/mobile/vso/v1/action/earnestMoneyOrder", parameters: parameters) { (result: Result<TspResponse<EarnestMoneyOrderResult>, Error>) in
            completion(result)
        }
    }
    
    /// 发起支付
    static func initiatePayment(orderNo: String, paymentChannel: String, completion: @escaping (Result<TspResponse<InitiatePaymentResult>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/action/initiatePayment", parameters: [
            "orderNo": orderNo,
            "paymentChannel": paymentChannel
        ]) { (result: Result<TspResponse<InitiatePaymentResult>, Error>) in
            completion(result)
        }
    }

    /// 发起购车合同签署（OTD-VSO-DSN-CR-014）
    ///
    /// POST /api/mobile/vso/v1/order/action/initiateContractSign
    /// - 账号只取登录态；服务端要求本人 + PREPARE_DELIVER(600) + full_payment
    /// - 重复发起幂等：SIGNING 复用 signNo，SIGNED/EFFECTIVE 返回当前事实
    static func initiateContractSign(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/initiateContractSign", parameters: [
            "orderNo": orderNo
        ]) { (result: Result<TspResponse<ContractInfo>, Error>) in
            completion(result)
        }
    }

    /// 查询当前购车合同（OTD-VSO-DSN-CR-014）
    ///
    /// GET /api/mobile/vso/v1/order/{orderNo}/contract
    /// - 无合同时业务码 201061（视为未签署，不是错误）
    /// - signUrl 仅 SIGNING 时返回
    static func getContract(orderNo: String, completion: @escaping (Result<TspResponse<ContractInfo>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/order/" + orderNo + "/contract", parameters: [:]) { (result: Result<TspResponse<ContractInfo>, Error>) in
            completion(result)
        }
    }

    /// 重新发起支付（订单已失效，OTD-VSO-DSN-CR-005）
    static func reopenPayment(orderNo: String, completion: @escaping (Result<TspResponse<ReopenPaymentResult>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/reopenForPayment", parameters: [
            "orderNo": orderNo
        ]) { (result: Result<TspResponse<ReopenPaymentResult>, Error>) in
            completion(result)
        }
    }

    /// 查询支付单
    static func getPayment(orderNo: String, paymentNo: String, completion: @escaping (Result<TspResponse<PaymentRecord>, Error>) -> Void) {
        let path = "/api/mobile/vso/v1/order/" + orderNo + "/payment/" + paymentNo
        TspManager.requestGet(path: path, parameters: [:]) { (result: Result<TspResponse<PaymentRecord>, Error>) in
            completion(result)
        }
    }

    /// 查询订单支付记录
    static func listPayments(orderNo: String, completion: @escaping (Result<TspResponse<[PaymentRecord]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/order/" + orderNo + "/payments", parameters: [:]) { (result: Result<TspResponse<[PaymentRecord]>, Error>) in
            completion(result)
        }
    }
    
    /// 定金下订单
    static func downPaymentOrder(saleModelCode: String, orderNo: String, modelCode: String, variantCode: String, optionCodes: [String], agreementConfirmations: [AgreementConfirmation], customerType: String, paymentMethod: String, orderPersonType: Int, purchasePlan: Int, orderPersonName: String, orderPersonIdType: Int, orderPersonIdNum: String, licenseCityCode: String, orderStoreCode: String, deliveryStoreCode: String, completion: @escaping (Result<TspResponse<DownPaymentOrderResult>, Error>) -> Void) {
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
        TspManager.requestPost(path: "/api/mobile/vso/v1/action/downPaymentOrder", parameters: parameters) { (result: Result<TspResponse<DownPaymentOrderResult>, Error>) in
            completion(result)
        }
    }
    
    /// 获取订单详情
    static func getOrder(orderNo: String, completion: @escaping (Result<TspResponse<Order>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/order/" + orderNo, parameters: [:]) { (result: Result<TspResponse<Order>, Error>) in
            completion(result)
        }
    }
    
    /// 取消订单
    static func cancelOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/cancel", parameters: ["orderNo":orderNo]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 查询订单时间线
    static func getOrderTimeline(orderNo: String, completion: @escaping (Result<TspResponse<[OrderTimelineEvent]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/vso/v1/order/" + orderNo + "/timeline", parameters: [:]) { (result: Result<TspResponse<[OrderTimelineEvent]>, Error>) in
            completion(result)
        }
    }

    /// 申请退款
    static func requestRefund(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/requestRefund", parameters: ["orderNo": orderNo]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 意向金转定金
    static func earnestMoneyToDownPayment(parameters: [String: Any], completion: @escaping (Result<TspResponse<EarnestToDownResponse>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/earnestMoneyToDownPayment", parameters: parameters) { (result: Result<TspResponse<EarnestToDownResponse>, Error>) in
            completion(result)
        }
    }

    /// 锁定订单
    static func lockOrder(orderNo: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/lock", parameters: ["orderNo": orderNo]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 修改订单配置
    static func modifyConfig(orderNo: String, optionCodes: [String], completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        let parameters: [String: Any] = [
            "orderNo": orderNo,
            "optionCodes": optionCodes
        ]
        TspManager.requestPost(path: "/api/mobile/vso/v1/order/action/modifyConfig", parameters: parameters) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 获取账号信息
    static func getAccountInfo(completion: @escaping (Result<TspResponse<AccountInfo>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/account/v1/profile", parameters: [:]) { (result: Result<TspResponse<AccountInfo>, Error>) in
            completion(result)
        }
    }
    
    /// 获取账号二维码信息
    static func getAccountQrcode(completion: @escaping (Result<TspResponse<AccountQrcode>, Error>) -> Void) {
        TspManager.requestGet(path: "/mp/account/qrcode", parameters: [:]) { (result: Result<TspResponse<AccountQrcode>, Error>) in
            completion(result)
        }
    }
    
    /// 申请头像上传凭证（IOS-APP-DSN-CR-003 §5.1）
    static func requestAvatarUpload(request: AvatarUploadRequest, completion: @escaping (Result<AvatarUploadTicket, AvatarUploadError>) -> Void) {
        AvatarRemoteAPIClient.shared.requestTicket(request, completion: completion)
    }

    /// 预签名直传 JPEG（IOS-APP-DSN-CR-003 §5.2）
    static func putAvatarBinary(url: String, data: Data, contentType: String, completion: @escaping (Result<Void, AvatarUploadError>) -> Void) {
        AvatarRemoteAPIClient.shared.uploadBinary(url: url, data: data, contentType: contentType, completion: completion)
    }

    /// 确认头像上传（IOS-APP-DSN-CR-003 §5.3）
    static func completeAvatarUpload(uploadId: String, completion: @escaping (Result<AvatarResult, AvatarUploadError>) -> Void) {
        AvatarRemoteAPIClient.shared.completeUpload(uploadId: uploadId, completion: completion)
    }
    
    /// 修改昵称
    static func modifyNickname(nickname: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/mp/account/action/modifyNickname", parameters: ["nickname": nickname]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 修改签名简介
    static func modifyBio(bio: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/mp/account/action/modifyBio", parameters: ["bio": bio]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 修改性别
    static func modifyGender(gender: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/mp/account/action/modifyGender", parameters: ["gender": gender]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 修改生日
    static func modifyBirthday(birthday: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/mp/account/action/modifyBirthday", parameters: ["birthday": birthday]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 修改城市
    static func modifyCity(city: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        TspManager.requestPost(path: "/mp/account/action/modifyCity", parameters: ["city": city]) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    /// 统一更新用户资料
    /// 头像只允许通过确认端点写入，本接口不再传 avatarUrl（IOS-APP-DSN-CR-003 RD-003-8）
    static func updateProfile(nickname: String?, gender: Int?, birthday: String?, regionCode: String?, regionName: String?, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        var params: [String: Any] = [:]
        if let nickname = nickname { params["nickname"] = nickname }
        if let gender = gender { params["gender"] = gender }
        if let birthday = birthday { params["birthday"] = birthday }
        if let regionCode = regionCode { params["regionCode"] = regionCode }
        if let regionName = regionName { params["regionName"] = regionName }
        TspManager.requestPut(path: "/api/mobile/account/v1/profile", parameters: params) { (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }
    
    // MARK: - 探索页只读 API（IOS-APP-DSN-CR-012）

    /// 已启用频道列表
    static func getExploreChannels(completion: @escaping (Result<TspResponse<[ExploreChannelDTO]>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/explore/v1/channels", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 当前频道页面（条件 GET，支持 ETag / HTTP 304）
    static func getExploreCurrentPage(channelCode: String,
                                      pageSize: Int,
                                      ifNoneMatch: String?,
                                      completion: @escaping (Result<TspManager.ConditionalGetOutcome<ExplorePageDTO>, Error>) -> Void) {
        TspManager.requestConditionalGet(
            path: "/api/mobile/explore/v1/pages/current",
            parameters: ["channelCode": channelCode, "pageSize": pageSize],
            ifNoneMatch: ifNoneMatch,
            completion: completion
        )
    }

    /// 文章流独立游标分页
    static func getExploreArticleFeed(channelCode: String,
                                      componentId: String,
                                      releaseId: String,
                                      cursor: String?,
                                      pageSize: Int,
                                      completion: @escaping (Result<TspResponse<ExploreFeedPageDTO>, Error>) -> Void) {
        var parameters: Parameters = [
            "channelCode": channelCode,
            "componentId": componentId,
            "releaseId": releaseId,
            "pageSize": pageSize
        ]
        if let cursor = cursor, !cursor.isEmpty {
            parameters["cursor"] = cursor
        }
        TspManager.requestGet(path: "/api/mobile/explore/v1/article-feed", parameters: parameters, logResponseBody: false, completion: completion)
    }

    /// 社区流独立游标分页（`cursor` 为服务端不透明编码，客户端只透传）
    static func getExploreCommunityFeed(channelCode: String,
                                        componentId: String,
                                        releaseId: String,
                                        cursor: String?,
                                        pageSize: Int,
                                        completion: @escaping (Result<TspResponse<ExploreCommunityFeedPageDTO>, Error>) -> Void) {
        var parameters: Parameters = [
            "channelCode": channelCode,
            "componentId": componentId,
            "releaseId": releaseId,
            "pageSize": pageSize
        ]
        if let cursor = cursor, !cursor.isEmpty {
            parameters["cursor"] = cursor
        }
        TspManager.requestGet(path: "/api/mobile/explore/v1/community-feed",
                             parameters: parameters,
                             logResponseBody: false,
                             completion: completion)
    }

    /// 社群宫格物理分页（`page` 从 0 起）
    static func getExploreCommunityGroups(channelCode: String,
                                          componentId: String,
                                          releaseId: String,
                                          page: Int,
                                          size: Int,
                                          completion: @escaping (Result<TspResponse<ExploreCommunityGroupPageDTO>, Error>) -> Void) {
        let parameters: Parameters = [
            "channelCode": channelCode,
            "componentId": componentId,
            "releaseId": releaseId,
            "page": max(page, 0),
            "size": max(size, 1)
        ]
        TspManager.requestGet(path: "/api/mobile/explore/v1/community-groups",
                             parameters: parameters,
                             logResponseBody: false,
                             completion: completion)
    }

    /// 活动列表页码物理分页（`page` 从 0 起，`size` 沿用首屏页大小）
    static func getExploreActivityFeed(channelCode: String,
                                       componentId: String,
                                       releaseId: String,
                                       page: Int,
                                       size: Int,
                                       completion: @escaping (Result<TspResponse<ExploreActivityFeedPageDTO>, Error>) -> Void) {
        let parameters: Parameters = [
            "channelCode": channelCode,
            "componentId": componentId,
            "releaseId": releaseId,
            "page": max(page, 0),
            "size": max(size, 1)
        ]
        TspManager.requestGet(path: "/api/mobile/explore/v1/activity-feed",
                             parameters: parameters,
                             logResponseBody: false,
                             completion: completion)
    }

    /// 探索页聚合搜索（MKT-CMS-DSN-CR-011 / D-031）。
    ///
    /// - `keyword` 必填（服务端 trim 后 1~64，非法 105009）；
    /// - 五域各自可选 `{domain}Page`（0 基）/ `{domain}Size`（缺省 10、上限 50）；
    /// - 与发布版本无关：不带 `releaseId / componentId / cursor`，不写 ETag。
    static func getExploreSearch(keyword: String,
                                 pages: [ExploreSearchDomain: Int],
                                 sizes: [ExploreSearchDomain: Int],
                                 completion: @escaping (Result<TspResponse<ExploreSearchDTO>, Error>) -> Void) {
        var parameters: Parameters = ["keyword": keyword]
        for domain in ExploreSearchDomain.allCases {
            if let page = pages[domain] {
                parameters["\(domain.queryKey)Page"] = max(page, 0)
            }
            if let size = sizes[domain] {
                parameters["\(domain.queryKey)Size"] = min(max(size, 1), 50)
            }
        }
        TspManager.requestGet(path: "/api/mobile/explore/v1/search",
                             parameters: parameters,
                             logResponseBody: false,
                             completion: completion)
    }

    /// 指定文章修订详情
    static func getExploreArticleDetail(articleId: String,
                                        revisionId: String,
                                        completion: @escaping (Result<TspResponse<ExploreArticleDetailDTO>, Error>) -> Void) {
        let path = "/api/mobile/explore/v1/articles/\(explorePathComponent(articleId))/revisions/\(explorePathComponent(revisionId))"
        TspManager.requestGet(path: path, parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 指定卡片修订详情（游标分页）
    static func getExploreCardDetail(cardId: String,
                                     revisionId: String,
                                     cursor: String?,
                                     pageSize: Int,
                                     completion: @escaping (Result<TspResponse<ExploreCardDetailDTO>, Error>) -> Void) {
        let path = "/api/mobile/explore/v1/cards/\(explorePathComponent(cardId))/revisions/\(explorePathComponent(revisionId))"
        var parameters: Parameters = ["pageSize": pageSize]
        if let cursor = cursor, !cursor.isEmpty {
            parameters["cursor"] = cursor
        }
        TspManager.requestGet(path: path, parameters: parameters, logResponseBody: false, completion: completion)
    }

    /// 路径标识严格百分号编码（不解析、不合成游标）
    private static func explorePathComponent(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#%")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    // MARK: - 活动详情（IOS-APP-DSN-CR-027 §35）
    //
    // 契约（相对 `/api/mobile/activity/v1`，MKT-CMS-DSN-CR-008 §21）：
    //   GET /activities/{activityId}   当前发布修订 + 图集 + 正文 + 只读互动计数
    //
    // 响应含实时计数，服务端 `Cache-Control: no-cache` 且不使用 ETag；
    // 缺失/未发布/已下线 → 105019（不可读）。

    /// 活动详情（`data` 为 `ExploreActivityDetailDTO`）
    static func getActivityDetail(activityId: String,
                                  completion: @escaping (Result<TspResponse<ExploreActivityDetailDTO>, Error>) -> Void) {
        let path = "/api/mobile/activity/v1/activities/\(explorePathComponent(activityId))"
        TspManager.requestGet(path: path, parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 获取内容块
    static func getContentBlock(channel: String, completion: @escaping (Result<TspResponse<Array<ContentBlock>>, Error>) -> Void) {
        if(!AppGlobalState.shared.isMock) {
            TspManager.requestGet(path: "/account/mp/account/info", parameters: [:]) { (result: Result<TspResponse<Array<ContentBlock>>, Error>) in
                completion(result)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                var data: [ContentBlock] = []
                var carousels: [BaseContent] = []
                carousels.append(BaseContent.init(id: "1", type: "article", title: "尽享雪地之美", intro: "", images: ["https://i.ibb.co/V0HKKQLf/banner-snow-640.png"], ts: 1709114457603))
                carousels.append(BaseContent.init(id: "2", type: "", title: "露营最佳伴侣", intro: "", images: ["https://i.ibb.co/B2TZsns4/banner-camp-640.png"], ts: 1709114457603))
                carousels.append(BaseContent.init(id: "3", type: "subject", title: "一张图了解开源汽车", intro: "", images: ["https://i.ibb.co/4QvGWm9/banner-cockpit-640.png"], ts: 1709114457603))
                carousels.append(BaseContent.init(id: "4", type: "", title: "霸气尽显", intro: "", images: ["https://i.ibb.co/6cHRGjz6/banner-exposed-640.png"], ts: 1709114457603))
                data.append(ContentBlock.init(id: "1", type: "carousel", data: carousels))
                var navigations: [BaseContent] = []
                navigations.append(BaseContent.init(id: "1", type: "topic", title: "产品解读", images: ["https://i.ibb.co/C5hcvtFD/logo-product-320.png"], ts: 1709121879408))
                navigations.append(BaseContent.init(id: "2", type: "article", title: "订购新车", images: ["https://i.ibb.co/gLpVSh8W/logo-order-320.png"], ts: 1709122924212))
                navigations.append(BaseContent.init(id: "3", type: "subject", title: "试驾有礼", images: ["https://i.ibb.co/yFgNsysF/logo-test-drive-320.png"], ts: 1709123418329))
                navigations.append(BaseContent.init(id: "4", type: "subject", title: "附近门店", images: ["https://i.ibb.co/bwVTctF/logo-4s-320.png"], ts: 1709123418329))
                data.append(ContentBlock.init(id: "2", type: "navigation", data: navigations))
                var article: [BaseContent] = []
                article.append(BaseContent.init(
                    id: "1", type: "article", title: "开源汽车——旅途的最佳伴侣!",
                    intro: "趁春节假期，一家四口回了趟四川老家，途径乐山、石棉、泸定、康定、宜宾等地，总……",
                    images: [
                        "https://i.ibb.co/yF6DQGnN/image-sichuan-640-1.png",
                        "https://i.ibb.co/9m2kxNmp/image-sichuan-640-2.png",
                        "https://i.ibb.co/vxmyT91T/image-sichuan-640-3.png",
                        "https://i.ibb.co/TMQsB9J7/image-sichuan-640-4.png"
                    ],
                    ts: 1709124212841, username: "hwyz_leo",
                    avatar: "https://profile-photo.s3.cn-north-1.amazonaws.com.cn/files/avatar/50531/MTAxMDYzNDY0Nzd4d2h2cWFt/avatar.png?v=c4af49f3cbedbc00f76256a03298b663",
                    location: "万达广场",
                    commentCount: 3,
                    likeCount: 13
                ))
                data.append(ContentBlock.init(id: "3", type: "article", data: article))
                var topics: [BaseContent] = []
                topics.append(BaseContent.init(id: "1", type: "article", title: "首批车主用车心声", images: ["https://i.ibb.co/TxVZzMtF/image-topic-640-1.png"], ts: 1709182971760))
                topics.append(BaseContent.init(id: "2", type: "article", title: "沉浸式露营", images: ["https://i.ibb.co/6Rwb1tjV/image-topic-640-2.png"], ts: 1709182971760))
                topics.append(BaseContent.init(id: "3", type: "article", title: "内饰揭秘", images: ["https://i.ibb.co/7xcNTdX2/image-topic-640-3.png"], ts: 1709182971760))
                topics.append(BaseContent.init(id: "4", type: "article", title: "城市穿越", images: ["https://i.ibb.co/8LbQvbc4/image-topic-640-4.png"], ts: 1709182971760))
                data.append(ContentBlock.init(id: "4", type: "topic", title: "北境之旅，开源出发", data: topics))
                data.append(ContentBlock.init(id: "5", type: "article", data: article))
                let res = TspResponse(code: "000000", ts: Int64(Date().timeIntervalSince1970*1000), data: data)
                debugPrint("Mock API[getContentBlock] Response")
                completion(.success(res))
            }
        }
    }
    
    /// 获取文章
    static func getArticle(id: String, completion: @escaping (Result<TspResponse<Article>, Error>) -> Void) {
        if(!AppGlobalState.shared.isMock) {
            TspManager.requestGet(path: "/account/mp/account/info", parameters: [:]) { (result: Result<TspResponse<Article>, Error>) in
                completion(result)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let data: Article = mockArticle()
                let res = TspResponse(code: "000000", ts: Int64(Date().timeIntervalSince1970*1000), data: data)
                debugPrint("Mock API[getArticle] Response")
                completion(.success(res))
            }
        }
    }
    
    /// 获取话题
    static func getSubject(id: String, completion: @escaping (Result<TspResponse<Subject>, Error>) -> Void) {
        if(!AppGlobalState.shared.isMock) {
            TspManager.requestGet(path: "/account/mp/account/info", parameters: [:]) { (result: Result<TspResponse<Subject>, Error>) in
                completion(result)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let data: Subject = Subject.init(
                    id: "1",
                    title: "旅途的最佳伴侣！",
                    image: "https://pic.imgdb.cn/item/65df13699f345e8d033d24f6.png",
                    userCount: 23,
                    articleCount: 55,
                    defaultContent: [
                        BaseContent.init(id: "1", type: "article", title: "开启露营模式！", intro: "开着汽车，带着家人，帐篷打开，气炉点燃。热腾腾的粥，香喷喷的米饭。", images: [
                            "https://pic.imgdb.cn/item/65e17d2b9f345e8d038aab68.png",
                            "https://pic.imgdb.cn/item/65e17d549f345e8d038b84aa.png"
                        ], ts: 1709275436479, username: "夜月", location: "上海市"),
                        BaseContent.init(id: "2", type: "article", title: "燃行冬日，立即出发！", intro: "时光跌跌撞撞，季节来来往往", images: [
                            "https://pic.imgdb.cn/item/65df12989f345e8d033afff7.png"
                        ], ts: 1709275436479, username: "越野爱好者", location: "山东省")
                    ],
                    latestContent: [
                        BaseContent.init(id: "1", type: "article", title: "带我去看冬日的春意", intro: "第一次开着汽车带着家人走山道，选了一个好的不能再好的天气去附近的百花山露营", images: [
                            "https://pic.imgdb.cn/item/65e17e9a9f345e8d038f171a.png",
                            "https://pic.imgdb.cn/item/65e17ea99f345e8d038f3c9a.png"
                        ], ts: 1709275436479, username: "Alle22", location: "青海省"),
                        BaseContent.init(id: "2", type: "article", title: "黎族山区自驾", intro: "黎族山区", images: [
                            "https://pic.imgdb.cn/item/65df27319f345e8d03780cb0.png"
                        ], ts: 1709275436479, username: "旅游达人", location: "河南省")
                    ]
                )
                let res = TspResponse(code: "000000", ts: Int64(Date().timeIntervalSince1970*1000), data: data)
                debugPrint("Mock API[getSubject] Response")
                completion(.success(res))
            }
        }
    }
    
    /// 获取专题
    static func getTopic(id: String, completion: @escaping (Result<TspResponse<Topic>, Error>) -> Void) {
        if(!AppGlobalState.shared.isMock) {
            TspManager.requestGet(path: "/account/mp/account/info", parameters: [:]) { (result: Result<TspResponse<Topic>, Error>) in
                completion(result)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let data: Topic = Topic.init(
                    id: "1",
                    title: "产品解读",
                    image: "https://pic.imgdb.cn/item/65df4e159f345e8d0301a944.png",
                    contents: [
                        BaseContent.init(id: "1", type: "article", title: "智能穿越助你探索山西", images: ["https://pic.imgdb.cn/item/65e012a79f345e8d03444608.png"], ts: 1709284625762, username: "hwyz_leo", avatar: "https://profile-photo.s3.cn-north-1.amazonaws.com.cn/files/avatar/50531/MTAxMDYzNDY0Nzd4d2h2cWFt/avatar.png?v=c4af49f3cbedbc00f76256a03298b663"),
                        BaseContent.init(id: "2", type: "article", title: "户外露营生活新选择", images: ["https://pic.imgdb.cn/item/65df3bb89f345e8d03c2306c.png"], ts: 1709284625762, username: "山高第九"),
                        BaseContent.init(id: "3", type: "article", title: "一键舒享的航空座椅", images: ["https://pic.imgdb.cn/item/65df13639f345e8d033d11fb.png"], ts: 1709284625762, username: "一起探索")
                    ]
                )
                let res = TspResponse(code: "000000", ts: Int64(Date().timeIntervalSince1970*1000), data: data)
                debugPrint("Mock API[getTopic] Response")
                completion(.success(res))
            }
        }
    }
    
    /// 点赞文章
    static func likeArticle(id: String, liked: Bool, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        if(!AppGlobalState.shared.isMock) {
            TspManager.requestPost(path: "/account/mp/account/action/modifyBirthday", parameters: ["id": id]) { (result: Result<TspResponse<NoReply>, Error>) in
                completion(result)
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let res = TspResponse<NoReply>(code: "000000", ts: Int64(Date().timeIntervalSince1970*1000))
                debugPrint("Mock API[likeArticle] Response")
                completion(.success(res))
            }
        }
    }
    
    // MARK: - 绑车激活（IOV-TSP-DSN-CR-017 C 端接口）
    //
    // 不使用 mock 伪造绑定结果：扫码 / 取消 / 确认 / 操作查询均走真实链路，
    // 服务端不可用时按未知/失败如实展示。

    /// 查询当前账号在指定 VIN 上的人车关系（IOV-TSP-DSN-CR-018）
    /// GET /api/mobile/activation/v1/binding?vin=...
    /// - accountId 只取登录态；VIN 必须为单个合法 17 位值
    static func queryUserVehicleRelation(vin: String,
                                         completion: @escaping (Result<TspResponse<UserVehicleRelationResult>, Error>) -> Void) {
        TspManager.requestGet(path: "/api/mobile/activation/v1/binding",
                              parameters: ["vin": vin]) { (result: Result<TspResponse<UserVehicleRelationResult>, Error>) in
            completion(result)
        }
    }

    /// 扫码认领激活会话并获取最小待确认车辆信息
    /// POST /api/mobile/activation/v1/session/scan
    static func scanActivationSession(qrToken: String,
                                      completion: @escaping (Result<TspResponse<ActivationScanResult>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/activation/v1/session/scan",
                               parameters: ["qrToken": qrToken]) { (result: Result<TspResponse<ActivationScanResult>, Error>) in
            completion(result)
        }
    }

    /// 取消激活会话（不修改已有云端关系）
    /// POST /api/mobile/activation/v1/session/cancel?sessionId=...
    static func cancelActivationSession(sessionId: String,
                                        completion: @escaping (Result<TspResponse<Bool>, Error>) -> Void) {
        let encoded = sessionId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? sessionId
        TspManager.requestPost(path: "/api/mobile/activation/v1/session/cancel?sessionId=\(encoded)",
                               parameters: [:]) { (result: Result<TspResponse<Bool>, Error>) in
            completion(result)
        }
    }

    /// 确认绑定（幂等：同一 idempotencyKey + 同内容返回原结果）
    /// POST /api/mobile/activation/v1/binding/confirm
    static func confirmVehicleBinding(sessionId: String,
                                      idempotencyKey: String,
                                      completion: @escaping (Result<TspResponse<ActivationConfirmResult>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/activation/v1/binding/confirm",
                               parameters: [
                                   "sessionId": sessionId,
                                   "idempotencyKey": idempotencyKey
                               ]) { (result: Result<TspResponse<ActivationConfirmResult>, Error>) in
            completion(result)
        }
    }

    /// 查询绑定操作权威结果（仅本人操作；查询不到不等于已失败）
    /// GET /api/mobile/activation/v1/binding/operations/{operationId}
    static func queryBindingOperation(operationId: String,
                                      completion: @escaping (Result<TspResponse<ActivationOperationResult>, Error>) -> Void) {
        let encoded = operationId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? operationId
        TspManager.requestGet(path: "/api/mobile/activation/v1/binding/operations/\(encoded)",
                              parameters: [:]) { (result: Result<TspResponse<ActivationOperationResult>, Error>) in
            completion(result)
        }
    }

    // MARK: - 商城（IOS-APP-DSN-CR-018 / MKT-MALL-DSN-CR-002）
    //
    // 契约：`/api/mobile/mall/v1`。商品读取免登录；购物车/订单/地址要求登录。
    // 金额单位「分」（Long）；分页 `page` 从 0 开始、`size` ≤ 50。

    static let mallBasePath = "/api/mobile/mall/v1"

    /// 路径分量百分号编码（ID / code）
    private static func mallPathComponent(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    /// 频道
    static func mallChannels(completion: @escaping (Result<TspResponse<[MallChannel]>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/channels", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 轮播
    static func mallBanners(completion: @escaping (Result<TspResponse<[MallBanner]>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/banners", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 两级类目树
    static func mallCategories(completion: @escaping (Result<TspResponse<[MallCategory]>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/categories", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 在售商品列表（物理分页）
    static func mallProducts(categoryCode: String?,
                             keyword: String?,
                             sort: MallProductSort,
                             page: Int,
                             size: Int,
                             completion: @escaping (Result<TspResponse<MallPageResult<MallProductSummary>>, Error>) -> Void) {
        var parameters: Parameters = ["page": page, "size": size, "sort": sort.serverValue]
        if let categoryCode = categoryCode, !categoryCode.isEmpty {
            parameters["categoryCode"] = categoryCode
        }
        if let keyword = keyword?.trimmingCharacters(in: .whitespacesAndNewlines), !keyword.isEmpty {
            parameters["keyword"] = keyword
        }
        TspManager.requestGet(path: mallBasePath + "/products", parameters: parameters, logResponseBody: false, completion: completion)
    }

    /// 推荐位商品（仅启用且商品在售）
    static func mallRecommendProducts(page: Int,
                                      size: Int,
                                      completion: @escaping (Result<TspResponse<MallPageResult<MallRecommendSlot>>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/recommend/products",
                              parameters: ["page": page, "size": size],
                              logResponseBody: false,
                              completion: completion)
    }

    /// 专题列表
    static func mallTopics(completion: @escaping (Result<TspResponse<[MallTopic]>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/topics", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 专题详情
    static func mallTopicDetail(topicId: String,
                                completion: @escaping (Result<TspResponse<MallTopicDetail>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/topics/" + mallPathComponent(topicId),
                              parameters: [:],
                              logResponseBody: false,
                              completion: completion)
    }

    /// 商品详情（含多图与富文本）
    static func mallProductDetail(productId: String,
                                  completion: @escaping (Result<TspResponse<MallProductDetail>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/products/" + mallPathComponent(productId),
                              parameters: [:],
                              logResponseBody: false,
                              completion: completion)
    }

    /// 当前用户购物车
    static func mallCart(completion: @escaping (Result<TspResponse<MallCart>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/cart", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 加购（同商品累加数量）
    static func mallAddCartItem(productId: String,
                                quantity: Int,
                                completion: @escaping (Result<TspResponse<MallCart>, Error>) -> Void) {
        let request = MallCartAddRequest(productId: productId, quantity: quantity)
        let parameters = TspManager.model2Dic(request) ?? [:]
        TspManager.requestPost(path: mallBasePath + "/cart/items", parameters: parameters, completion: completion)
    }

    /// 修改数量（绝对数量）
    static func mallUpdateCartQuantity(itemId: String,
                                       quantity: Int,
                                       completion: @escaping (Result<TspResponse<MallCart>, Error>) -> Void) {
        let request = MallCartQuantityRequest(quantity: quantity)
        let parameters = TspManager.model2Dic(request) ?? [:]
        TspManager.requestPut(path: mallBasePath + "/cart/items/" + mallPathComponent(itemId),
                              parameters: parameters,
                              completion: completion)
    }

    /// 移除条目
    static func mallRemoveCartItem(itemId: String,
                                   completion: @escaping (Result<TspResponse<MallCart>, Error>) -> Void) {
        TspManager.requestDelete(path: mallBasePath + "/cart/items/" + mallPathComponent(itemId),
                                 parameters: [:],
                                 completion: completion)
    }

    /// 地址列表（默认在前，手机号脱敏）
    static func mallAddresses(completion: @escaping (Result<TspResponse<[MallAddress]>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/addresses", parameters: [:], logResponseBody: false, completion: completion)
    }

    /// 新增地址（首条自动默认）
    static func mallCreateAddress(_ request: MallAddressRequest,
                                  completion: @escaping (Result<TspResponse<MallAddress>, Error>) -> Void) {
        let parameters = TspManager.model2Dic(request) ?? [:]
        TspManager.requestPost(path: mallBasePath + "/addresses", parameters: parameters, completion: completion)
    }

    /// 修改地址
    static func mallUpdateAddress(addressId: String,
                                  request: MallAddressRequest,
                                  completion: @escaping (Result<TspResponse<MallAddress>, Error>) -> Void) {
        let parameters = TspManager.model2Dic(request) ?? [:]
        TspManager.requestPut(path: mallBasePath + "/addresses/" + mallPathComponent(addressId),
                              parameters: parameters,
                              completion: completion)
    }

    /// 删除地址（返回删除后是否仍存在默认地址）
    static func mallDeleteAddress(addressId: String,
                                  completion: @escaping (Result<TspResponse<MallAddressDeleteResult>, Error>) -> Void) {
        TspManager.requestDelete(path: mallBasePath + "/addresses/" + mallPathComponent(addressId),
                                 parameters: [:],
                                 completion: completion)
    }

    /// 设为默认地址
    static func mallSetDefaultAddress(addressId: String,
                                      completion: @escaping (Result<TspResponse<MallAddress>, Error>) -> Void) {
        TspManager.requestPost(path: mallBasePath + "/addresses/" + mallPathComponent(addressId) + "/default",
                               parameters: [:],
                               completion: completion)
    }

    /// 下单（勾选购物车条目 + 可选地址）
    static func mallCreateOrder(itemIds: [String],
                                addressId: String?,
                                completion: @escaping (Result<TspResponse<MallOrder>, Error>) -> Void) {
        let request = MallCreateOrderRequest(itemIds: itemIds, addressId: addressId)
        let parameters = TspManager.model2Dic(request) ?? [:]
        TspManager.requestPost(path: mallBasePath + "/orders", parameters: parameters, completion: completion)
    }

    /// 模拟支付
    static func mallPayOrder(orderId: String,
                             completion: @escaping (Result<TspResponse<MallOrder>, Error>) -> Void) {
        TspManager.requestPost(path: mallBasePath + "/orders/" + mallPathComponent(orderId) + "/action/pay",
                               parameters: [:],
                               completion: completion)
    }

    /// 取消待支付订单
    static func mallCancelOrder(orderId: String,
                                completion: @escaping (Result<TspResponse<MallOrder>, Error>) -> Void) {
        TspManager.requestPost(path: mallBasePath + "/orders/" + mallPathComponent(orderId) + "/action/cancel",
                               parameters: [:],
                               completion: completion)
    }

    /// 我的订单分页
    static func mallOrders(page: Int,
                           size: Int,
                           completion: @escaping (Result<TspResponse<MallPageResult<MallOrder>>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/orders",
                              parameters: ["page": page, "size": size],
                              logResponseBody: false,
                              completion: completion)
    }

    /// 我的订单详情
    static func mallOrderDetail(orderId: String,
                                completion: @escaping (Result<TspResponse<MallOrder>, Error>) -> Void) {
        TspManager.requestGet(path: mallBasePath + "/orders/" + mallPathComponent(orderId),
                              parameters: [:],
                              logResponseBody: false,
                              completion: completion)
    }

    // MARK: - 远程车辆操作（IOS-APP-DSN-CR-014 / IOV-TSP-DSN-CR-023）
    //
    // 契约（§6.1，相对 `/api/mobile/remote-operation/v1`）：
    //   POST /operations                          提交操作（必带 Idempotency-Key）
    //   GET  /operations/{operationId}            查询操作（唯一终态事实来源）
    //   GET  /vehicles/{vin}/status               读取快照（车况与能力目录唯一来源）
    //   POST /vehicles/{vin}/status/refresh       刷新快照（必带 Idempotency-Key，返回 202 + OperationVo）
    //
    // 旧同步车控端点（/unlockVehicle、/lockVehicle、/setWindow、/setTrunk、/mp/rvc/**）服务端已
    // `row_valid = 0` 退役，客户端调用与方法一并删除（D-014-14），**不保留**运行期开关。

    static let remoteControlBasePath = "/api/mobile/remote-operation/v1"

    /// 提交操作：一次意图一次提交，必带 `Idempotency-Key`；成功与幂等回放均为 202
    static func submitRemoteOperation(vin: String,
                                      request: RemoteOperationSubmitRequest,
                                      idempotencyKey: String,
                                      completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        let parameters = TspManager.model2Dic(request) ?? [:]
        var headers = HTTPHeaders()
        headers["Idempotency-Key"] = idempotencyKey
        TspManager.requestPostWithMetadata(path: remoteControlBasePath + "/operations",
                                           parameters: parameters,
                                           extraHeaders: headers) { (result: Result<TspManager.MetadataEnvelope<RemoteOperationAcceptedDTO>, Error>) in
            switch result {
            case let .success(payload):
                completion(.success(RemoteControlHTTPEnvelope(statusCode: payload.metadata.statusCode,
                                                              headers: payload.metadata.headers,
                                                              envelope: payload.response,
                                                              rawData: payload.metadata.data)))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    /// 查询操作（`operationId` 进路径前按 alphanumerics 编码）
    static func queryRemoteOperation(operationId: String,
                                     completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>) -> Void) {
        let encoded = operationId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? operationId
        TspManager.requestGetWithMetadata(path: remoteControlBasePath + "/operations/" + encoded,
                                          parameters: [:]) { (result: Result<TspManager.MetadataEnvelope<RemoteOperationDTO>, Error>) in
            switch result {
            case let .success(payload):
                completion(.success(RemoteControlHTTPEnvelope(statusCode: payload.metadata.statusCode,
                                                              headers: payload.metadata.headers,
                                                              envelope: payload.response,
                                                              rawData: payload.metadata.data)))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    /// 读取车况快照（字段 / 能力目录唯一事实来源）
    static func getVehicleStatus(vin: String,
                                 completion: @escaping (Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>) -> Void) {
        let encoded = vin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? vin
        TspManager.requestGetWithMetadata(path: remoteControlBasePath + "/vehicles/" + encoded + "/status",
                                          parameters: [:]) { (result: Result<TspManager.MetadataEnvelope<VehicleStatusSnapshotDTO>, Error>) in
            switch result {
            case let .success(payload):
                completion(.success(RemoteControlHTTPEnvelope(statusCode: payload.metadata.statusCode,
                                                              headers: payload.metadata.headers,
                                                              envelope: payload.response,
                                                              rawData: payload.metadata.data)))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    /// 刷新车况快照：等价 `POST /operations` + `operationType=STATE_REFRESH`，返回 202 + 同一 OperationVo
    /// （**不返回字段**；随后必须再读一次 `GET status`）
    static func refreshVehicleStatus(vin: String,
                                     requestedFields: [String]?,
                                     idempotencyKey: String,
                                     completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        let encoded = vin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? vin
        let request = RemoteOperationSubmitRequest(vin: vin,
                                                  operationType: RemoteOperationType.stateRefresh.rawValue,
                                                  targets: nil,
                                                  requestedFields: requestedFields)
        let parameters = TspManager.model2Dic(request) ?? [:]
        var headers = HTTPHeaders()
        headers["Idempotency-Key"] = idempotencyKey
        TspManager.requestPostWithMetadata(path: remoteControlBasePath + "/vehicles/" + encoded + "/status/refresh",
                                           parameters: parameters,
                                           extraHeaders: headers) { (result: Result<TspManager.MetadataEnvelope<RemoteOperationAcceptedDTO>, Error>) in
            switch result {
            case let .success(payload):
                completion(.success(RemoteControlHTTPEnvelope(statusCode: payload.metadata.statusCode,
                                                              headers: payload.metadata.headers,
                                                              envelope: payload.response,
                                                              rawData: payload.metadata.data)))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }


    // MARK: - 设备推送端点（IOS-APP-DSN-CR-015 D-015-4）

    /// 上报 / 清除当前设备的推送端点。
    ///
    /// `POST /api/mobile/account/v1/devices/push`；公共头（`X-Device-Id` / `X-Client-Id` /
    /// `X-Client-Type`）与 token 有效性由 `TspManager` 统一处理。
    /// 清除时 `pushToken` 传空串（字段必须存在）。
    static func reportDevicePush(_ request: DevicePushReportRequest,
                                 completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        var parameters: Parameters = [
            "deviceId": request.deviceId,
            "pushToken": request.pushToken,
            "channel": request.channel,
            "appId": request.appId
        ]
        if let os = request.os, !os.isEmpty {
            parameters["os"] = os
        }
        TspManager.requestPost(path: "/api/mobile/account/v1/devices/push", parameters: parameters) {
            (result: Result<TspResponse<NoReply>, Error>) in
            completion(result)
        }
    }

    // MARK: - MDM 车体图渲染清单（IOS-APP-DSN-CR-021 §29.4）

    /// MDM 移动端车体图渲染清单（MDM-DSN-CR-044）。
    ///
    /// `POST /api/mobile/vehicleBody/v1/resolve`；入参为字典，由 `VehicleBodyLocator` 纯函数构造，
    /// 两种定位形态互斥（configurationCode / modelCode + bodyColorOptionCode）。
    /// 成功码为 `000000`；`812151 / 812154 / 812155` 等业务码由 Service 统一降级，不新增全局错误码表。
    static func resolveVehicleBody(_ parameters: [String: Any],
                                   completion: @escaping (Result<TspResponse<VehicleBodyResolveResponse>, Error>) -> Void) {
        TspManager.requestPost(path: "/api/mobile/vehicleBody/v1/resolve", parameters: parameters, completion: completion)
    }

    // MARK: - 消息中心（IOS-APP-DSN-CR-022 §30.3，EDD-UMR-DSN-CR-004）
    //
    // 契约（相对 `/api/mobile/message/v1`）：
    //   GET    /categories              有效分类（含未读数）
    //   GET    /page                    游标分页（cursor / pageSize / categoryCode）
    //   GET    /unread-count            总数 + 各分类未读数
    //   GET    /{id}                    详情（默认不自动标记已读）
    //   POST   /{id}/read               单条已读（幂等，空 data）
    //   POST   /read-all?categoryCode   全部已读（data = 影响行数）
    //   DELETE /{id}                    逻辑删除（空 data）
    //
    // 账号由 SGW 解析 CIAM Token 后透传 `X-Account-Id`，App 不自行拼账号、不发送该头。
    // 所有端点保留 HTTP 状态码：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码，
    // 两者都可能是 `100001`，只能靠状态码区分（§30.5）。

    static let messageBasePath = "/api/mobile/message/v1"
    static let messageDefaultPageSize = 20
    static let messageMaxPageSize = 50

    /// 分类列表
    static func messageCategories(completion: @escaping (Result<TspManager.MetadataEnvelope<[MessageCategoryItem]>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: messageBasePath + "/categories",
                                          parameters: [:],
                                          completion: completion)
    }

    /// 游标分页（`publishTime` 倒序；pageSize 默认 20、上限 50）
    static func messagePage(cursor: String?,
                            pageSize: Int = TspApi.messageDefaultPageSize,
                            categoryCode: String?,
                            completion: @escaping (Result<TspManager.MetadataEnvelope<MessagePage>, Error>) -> Void) {
        var parameters: Parameters = ["pageSize": min(max(pageSize, 1), messageMaxPageSize)]
        if let cursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cursor.isEmpty {
            parameters["cursor"] = cursor
        }
        if let code = categoryCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            parameters["categoryCode"] = code
        }
        TspManager.requestGetWithMetadata(path: messageBasePath + "/page",
                                          parameters: parameters,
                                          completion: completion)
    }

    /// 未读数（总数与各分类）
    static func messageUnreadCount(completion: @escaping (Result<TspManager.MetadataEnvelope<MessageUnreadCount>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: messageBasePath + "/unread-count",
                                          parameters: [:],
                                          completion: completion)
    }

    /// 详情（不自动标记已读）
    static func messageDetail(messageId: Int64,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<MessageItem>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: messageBasePath + "/" + String(messageId),
                                          parameters: [:],
                                          completion: completion)
    }

    /// 单条已读（幂等，空 data）
    static func messageRead(messageId: Int64,
                            completion: @escaping (Result<TspManager.MetadataEnvelope<NoReply>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: messageBasePath + "/" + String(messageId) + "/read",
                                           parameters: [:],
                                           completion: completion)
    }

    /// 全部已读（可带分类；`data` 为影响行数）
    static func messageReadAll(categoryCode: String?,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<Int>, Error>) -> Void) {
        var path = messageBasePath + "/read-all"
        if let code = categoryCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            let encoded = code.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? code
            path += "?categoryCode=" + encoded
        }
        TspManager.requestPostWithMetadata(path: path, parameters: [:], completion: completion)
    }

    /// 逻辑删除本账号收件箱记录（不删除消息主体）
    static func messageDelete(messageId: Int64,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<NoReply>, Error>) -> Void) {
        TspManager.requestDeleteWithMetadata(path: messageBasePath + "/" + String(messageId),
                                             parameters: [:],
                                             completion: completion)
    }

    // MARK: - 社区（IOS-APP-DSN-CR-023 §3，MKT-COMM-DSN-CR-001）
    //
    // 契约（相对 `/api/mobile/comm/v1`）：
    //   GET /user/{userId}/profile   个人主页统计（本人访问时 self=true）
    //
    // 账号由 SGW 解析 CIAM Token 后透传 `X-Account-Id`，App 不自行拼账号、不发送该头。
    // 保留 HTTP 状态码：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码，
    // 只能靠状态码区分（§4）。

    static let commBasePath = "/api/mobile/comm/v1"

    /// 社区个人主页统计（成功码 `000000`，`data` 为 `CommProfile`）
    static func commProfile(userId: String,
                            completion: @escaping (Result<TspManager.MetadataEnvelope<CommProfile>, Error>) -> Void) {
        let encoded = userId.addingPercentEncoding(withAllowedCharacters: pathSegmentAllowed) ?? userId
        TspManager.requestGetWithMetadata(path: commBasePath + "/user/" + encoded + "/profile",
                                          parameters: [:],
                                          completion: completion)
    }

    /// 用户发布的帖子分页（`GET /user/{userId}/posts`，page 0 基）
    ///
    /// 契约（MKT-COMM 已实现，IOS-APP-DSN-CR-033）：返回 `CommPageView<CommPostView>`，
    /// 仅含已发布帖子、排除拉黑关系；查看本人帖子需登录，账号由 SGW 从 Token 解析。
    /// `userId` 作为路径段严格编码（`/` 不改变路由层级）。
    static func commUserPosts(userId: String,
                              page: Int,
                              size: Int,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommPostDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/user/" + encodePathSegment(userId) + "/posts",
                                          parameters: ["page": max(page, 0), "size": max(size, 1)],
                                          completion: completion)
    }

    // MARK: - 社区关注 / 粉丝（IOS-APP-DSN-CR-034 §42.2，MKT-COMM-DSN-CR-009/010）
    //
    // 契约（相对 `/api/mobile/comm/v1`）：
    //   POST   /follow                        关注（body `{targetUserId}`，幂等）
    //   DELETE /follow?targetUserId=          取消关注（服务端为 query 参数，DELETE 不走 JSON body）
    //   GET    /user/{userId}/followers       粉丝列表（page 0 基）
    //   GET    /user/{userId}/following       关注列表（page 0 基）
    //
    // 关注 / 取关需登录；列表与主页匿名可读。缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码（104xxx）。

    /// 关注（幂等，需登录）
    static func commFollow(targetUserId: String,
                           completion: @escaping (Result<TspManager.MetadataEnvelope<CommFollowDTO>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: commBasePath + "/follow",
                                           parameters: ["targetUserId": targetUserId],
                                           completion: completion)
    }

    /// 取消关注（幂等，需登录；服务端为 query 参数）
    static func commUnfollow(targetUserId: String,
                             completion: @escaping (Result<TspManager.MetadataEnvelope<CommFollowDTO>, Error>) -> Void) {
        let path = commBasePath + "/follow?targetUserId=" + encodePathSegment(targetUserId)
        TspManager.requestDeleteWithMetadata(path: path, parameters: [:], completion: completion)
    }

    /// 粉丝列表分页（匿名可读，page 0 基）
    static func commFollowers(userId: String,
                              page: Int,
                              size: Int,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/user/" + encodePathSegment(userId) + "/followers",
                                          parameters: ["page": max(page, 0), "size": max(size, 1)],
                                          completion: completion)
    }

    /// 关注列表分页（匿名可读，page 0 基）
    static func commFollowing(userId: String,
                              page: Int,
                              size: Int,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/user/" + encodePathSegment(userId) + "/following",
                                          parameters: ["page": max(page, 0), "size": max(size, 1)],
                                          completion: completion)
    }

    // MARK: - 社区帖子 / 评论 / 社群（IOS-APP-DSN-CR-026 §34.4）
    //
    // 契约（相对 `/api/mobile/comm/v1`，MKT-COMM-DSN-CR-005）：
    //   GET    /post/{postId}                 帖子详情 + 根评论一页
    //   GET    /comment/{rootId}/replies      楼中楼回复分页（page 0 基）
    //   POST   /comment                       发表评论 / 回复（需登录）
    //   DELETE /comment/{commentId}           删除自己的评论（需登录）
    //   GET    /group/{groupId}               群详情（公开只读）
    //   GET    /group/{groupId}/posts         群内帖子分页（公开只读，page 0 基）
    //
    // 浏览匿名可用：无会话时不带 `Authorization`，不发送 `X-Account-Id`。
    // 保留 HTTP 状态码：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码。

    /// 帖子详情（返回 post + 根评论一页）
    static func commPostDetail(postId: String,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPostDetailDTO>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/post/" + encodePathSegment(postId),
                                          parameters: [:],
                                          completion: completion)
    }

    /// 楼中楼回复分页（`page` 从 0 起）
    static func commCommentReplies(rootId: String,
                                   page: Int,
                                   size: Int,
                                   completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommCommentDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/comment/" + encodePathSegment(rootId) + "/replies",
                                          parameters: ["page": max(page, 0), "size": max(size, 1)],
                                          completion: completion)
    }

    /// 发表评论 / 回复（需登录）
    static func commCommentCreate(postId: String,
                                  content: String,
                                  parentId: String?,
                                  completion: @escaping (Result<TspManager.MetadataEnvelope<CommCommentDTO>, Error>) -> Void) {
        var body: [String: Any] = ["postId": postId, "content": content]
        if let parentId = parentId, !parentId.isEmpty {
            body["parentId"] = parentId
        }
        TspManager.requestPostWithMetadata(path: commBasePath + "/comment",
                                           parameters: body,
                                           completion: completion)
    }

    /// 删除自己的评论（需登录）
    static func commCommentDelete(commentId: String,
                                  completion: @escaping (Result<TspManager.MetadataEnvelope<NoReply>, Error>) -> Void) {
        TspManager.requestDeleteWithMetadata(path: commBasePath + "/comment/" + encodePathSegment(commentId),
                                             parameters: [:],
                                             completion: completion)
    }

    /// 群详情（公开只读）
    static func commGroupDetail(groupId: String,
                                completion: @escaping (Result<TspManager.MetadataEnvelope<CommGroupDTO>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/group/" + encodePathSegment(groupId),
                                          parameters: [:],
                                          completion: completion)
    }

    /// 群内帖子分页（公开只读，`page` 从 0 起）
    static func commGroupPosts(groupId: String,
                               page: Int,
                               size: Int,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommPostDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/group/" + encodePathSegment(groupId) + "/posts",
                                          parameters: ["page": max(page, 0), "size": max(size, 1)],
                                          completion: completion)
    }

    // MARK: - 通用互动（活动评论 / 点赞 / 计数，IOS-APP-DSN-CR-027 §35.5）
    //
    // 契约（相对 `/api/mobile/comm/v1`，MKT-COMM-DSN-CR-007 §19.5.2）：
    //   GET    /comment/list?bizType=&bizId=&page=&size=   按目标取一级评论（page 0 基，本人待审可见）
    //   POST   /comment                                    评论 / 回复（bizType + bizId，需登录）
    //   GET    /interaction/stat?bizType=&bizId=           计数与点赞状态（匿名可读）
    //   POST   /like   {targetType,targetId}              点赞（幂等，需登录）
    //   DELETE /like?targetType=&targetId=                取消点赞（幂等，需登录）
    //
    // 读路径不调 CMS；活动下线后历史评论与计数仍可读。

    /// 按互动目标取一级评论（`page` 从 0 起）
    static func commCommentList(bizType: String,
                               bizId: String,
                               page: Int,
                               size: Int,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommCommentDTO>>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/comment/list",
                                          parameters: [
                                              "bizType": bizType,
                                              "bizId": bizId,
                                              "page": max(page, 0),
                                              "size": max(size, 1)
                                          ],
                                          completion: completion)
    }

    /// 按互动目标发表评论 / 回复（需登录）
    static func commCommentCreate(bizType: String,
                                  bizId: String,
                                  content: String,
                                  parentId: String?,
                                  completion: @escaping (Result<TspManager.MetadataEnvelope<CommCommentDTO>, Error>) -> Void) {
        var body: [String: Any] = ["bizType": bizType, "bizId": bizId, "content": content]
        if let parentId = parentId, !parentId.isEmpty {
            body["parentId"] = parentId
        }
        TspManager.requestPostWithMetadata(path: commBasePath + "/comment",
                                           parameters: body,
                                           completion: completion)
    }

    /// 互动计数与点赞状态（匿名可读；`liked` 匿名恒 false）
    static func commInteractionStat(bizType: String,
                                    bizId: String,
                                    completion: @escaping (Result<TspManager.MetadataEnvelope<CommInteractionStatDTO>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: commBasePath + "/interaction/stat",
                                          parameters: ["bizType": bizType, "bizId": bizId],
                                          completion: completion)
    }

    /// 点赞（`targetType=ACTIVITY`，幂等，需登录）
    static func commLike(targetType: String,
                         targetId: String,
                         completion: @escaping (Result<TspManager.MetadataEnvelope<CommLikeDTO>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: commBasePath + "/like",
                                           parameters: ["targetType": targetType, "targetId": targetId],
                                           completion: completion)
    }

    /// 取消点赞（服务端为 query 参数，DELETE 不走 JSON body）
    static func commUnlike(targetType: String,
                           targetId: String,
                           completion: @escaping (Result<TspManager.MetadataEnvelope<CommLikeDTO>, Error>) -> Void) {
        let type = targetType.addingPercentEncoding(withAllowedCharacters: pathSegmentAllowed) ?? targetType
        let id = targetId.addingPercentEncoding(withAllowedCharacters: pathSegmentAllowed) ?? targetId
        let path = commBasePath + "/like?targetType=" + type + "&targetId=" + id
        TspManager.requestDeleteWithMetadata(path: path, parameters: [:], completion: completion)
    }

    // MARK: - 社区帖子写操作与图片上传（IOS-APP-DSN-CR-032 §40.3）
    //
    // 契约（相对 `/api/mobile/comm/v1`，均需登录）：
    //   POST   /post                            发帖（进入待审核）
    //   PUT    /post/{postId}                   编辑（重新进入待审核）
    //   DELETE /post/{postId}                   删除（仅作者）
    //   POST   /post/{postId}/repost            转发（附言可空）
    //   POST   /image/uploads                   申请图片预签名直传
    //   PUT    <uploadUrl>                      直传二进制（不经 TspManager、无鉴权头）
    //   POST   /image/uploads/{objectId}/complete 完成确认取 accessUrl
    //
    // 全部保留 HTTP 状态码：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码（104xxx）。

    /// 发帖（`content` 可空：仅图片）
    static func commPostCreate(content: String?,
                               images: [String],
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPostDTO>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: commBasePath + "/post",
                                           parameters: postBody(content: content, images: images),
                                           completion: completion)
    }

    /// 编辑帖子（重新进入待审核）
    static func commPostUpdate(postId: String,
                               content: String?,
                               images: [String],
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPostDTO>, Error>) -> Void) {
        TspManager.requestPutWithMetadata(path: commBasePath + "/post/" + encodePathSegment(postId),
                                          parameters: postBody(content: content, images: images),
                                          completion: completion)
    }

    /// 删除自己的帖子
    static func commPostDelete(postId: String,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<NoReply>, Error>) -> Void) {
        TspManager.requestDeleteWithMetadata(path: commBasePath + "/post/" + encodePathSegment(postId),
                                             parameters: [:],
                                             completion: completion)
    }

    /// 转发帖子（仅附言，不传图片）
    static func commPostRepost(postId: String,
                               content: String?,
                               completion: @escaping (Result<TspManager.MetadataEnvelope<CommPostDTO>, Error>) -> Void) {
        var body: [String: Any] = [:]
        if let content = content, !content.isEmpty {
            body["content"] = content
        }
        TspManager.requestPostWithMetadata(path: commBasePath + "/post/" + encodePathSegment(postId) + "/repost",
                                           parameters: body,
                                           completion: completion)
    }

    /// 申请图片上传（返回 EDD-OSS 预签名 PUT 地址）
    static func commImageUploadGenerate(originalFilename: String,
                                        contentType: String,
                                        size: Int64,
                                        completion: @escaping (Result<TspManager.MetadataEnvelope<CommImageUploadTaskDTO>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: commBasePath + "/image/uploads",
                                           parameters: [
                                               "originalFilename": originalFilename,
                                               "contentType": contentType,
                                               "size": size
                                           ],
                                           completion: completion)
    }

    /// 完成图片上传确认（返回可访问地址 accessUrl）
    static func commImageUploadComplete(objectId: String,
                                        completion: @escaping (Result<TspManager.MetadataEnvelope<CommImageUploadedImageDTO>, Error>) -> Void) {
        TspManager.requestPostWithMetadata(path: commBasePath + "/image/uploads/" + encodePathSegment(objectId) + "/complete",
                                           parameters: [:],
                                           completion: completion)
    }

    /// 预签名地址直传（IOS-APP-DSN-CR-003 RD-003-3 / CR-032 §40.3）
    ///
    /// - 使用**绝对** `uploadUrl` 原值，不做 `tspUrl` 拼接、不改写 query；
    /// - 不经 `TspManager`，不携带 `Authorization` / `X-Client-Id` / `X-Device-Id`；
    /// - 仅发送 `Content-Type`（与申请响应值一致），非 2xx 由调用方判定为失败。
    static func commImagePutBinary(url: String,
                                   data: Data,
                                   contentType: String,
                                   completion: @escaping (Result<Int, Error>) -> Void) {
        TspManager.networkManagerProvider().putBinary(url: url,
                                                      data: data,
                                                      contentType: contentType,
                                                      completion: completion)
    }

    /// 发帖 / 编辑共用请求体：`images` 恒存在（空数组也是明确事实），`content` 为空则不传
    private static func postBody(content: String?, images: [String]) -> [String: Any] {
        var body: [String: Any] = ["images": images]
        if let content = content, !content.isEmpty {
            body["content"] = content
        }
        return body
    }

    /// 路径段严格百分号编码（`/` 不会改变路由层级）
    private static func encodePathSegment(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.addingPercentEncoding(withAllowedCharacters: pathSegmentAllowed) ?? trimmed
    }

    /// 路径段安全字符集：不允许 `/`，避免 userId 中的分隔符改变路由
    private static let pathSegmentAllowed: CharacterSet = {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return allowed
    }()

    // MARK: - 积分（IOS-APP-DSN-CR-024 §D-024-1，MKT-POINTS-DSN-CR-001 §16.6）
    //
    // 契约（相对 `/api/mobile/points/v1`）：
    //   GET /accounts/my                          本人积分账户
    //   GET /accounts/my/ledgers?direction&page&size 本人积分流水（0 基分页、occurredAt 倒序）
    //
    // 账号由服务端从登录上下文取，App 不传 userId、不发送 X-Account-Id。
    // 保留 HTTP 状态码：缺鉴权头是 HTTP 401，业务失败是 HTTP 200/4xx + 业务码。

    static let pointsBasePath = "/api/mobile/points/v1"
    static let pointsDefaultPageSize = 10
    static let pointsMaxPageSize = 50

    /// 本人积分账户（成功码 `000000`，`data` 为 `PointsAccountBean`）
    static func pointsAccount(completion: @escaping (Result<TspManager.MetadataEnvelope<PointsAccountBean>, Error>) -> Void) {
        TspManager.requestGetWithMetadata(path: pointsBasePath + "/accounts/my",
                                          parameters: [:],
                                          completion: completion)
    }

    /// 本人积分流水（direction 为空表示全部；page 从 0 开始）
    static func pointsLedgers(direction: PointsDirection?,
                              page: Int,
                              size: Int = TspApi.pointsDefaultPageSize,
                              completion: @escaping (Result<TspManager.MetadataEnvelope<PointsLedgerPageBean>, Error>) -> Void) {
        var parameters: Parameters = [
            "page": max(page, 0),
            "size": min(max(size, 1), pointsMaxPageSize)
        ]
        if let direction = direction {
            parameters["direction"] = direction.rawValue
        }
        TspManager.requestGetWithMetadata(path: pointsBasePath + "/accounts/my/ledgers",
                                          parameters: parameters,
                                          completion: completion)
    }

}
