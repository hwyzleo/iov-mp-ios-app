//
//  AccountProfileAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 账号资料域端点（IOS-APP-DSN-CR-036）
enum AccountProfileEndpoint: APIEndpoint {
    case getAccountInfo
    case getAccountQrcode
    case modifyNickname(nickname: String)
    case modifyBio(bio: String)
    case modifyGender(gender: String)
    case modifyBirthday(birthday: String)
    case modifyCity(city: String)
    case updateProfile(nickname: String?, gender: Int?, birthday: String?, regionCode: String?, regionName: String?)

    var path: String {
        switch self {
        case .getAccountInfo:
            return "/api/mobile/account/v1/profile"
        case .getAccountQrcode:
            return "/mp/account/qrcode"
        case .modifyNickname:
            return "/mp/account/action/modifyNickname"
        case .modifyBio:
            return "/mp/account/action/modifyBio"
        case .modifyGender:
            return "/mp/account/action/modifyGender"
        case .modifyBirthday:
            return "/mp/account/action/modifyBirthday"
        case .modifyCity:
            return "/mp/account/action/modifyCity"
        case .updateProfile:
            return "/api/mobile/account/v1/profile"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .getAccountInfo, .getAccountQrcode:
            return .get
        case .updateProfile:
            return .put
        case .modifyNickname, .modifyBio, .modifyGender, .modifyBirthday, .modifyCity:
            return .post
        }
    }

    var parameters: Parameters {
        switch self {
        case .getAccountInfo, .getAccountQrcode:
            return [:]
        case let .modifyNickname(nickname):
            return ["nickname": nickname]
        case let .modifyBio(bio):
            return ["bio": bio]
        case let .modifyGender(gender):
            return ["gender": gender]
        case let .modifyBirthday(birthday):
            return ["birthday": birthday]
        case let .modifyCity(city):
            return ["city": city]
        case let .updateProfile(nickname, gender, birthday, regionCode, regionName):
            var params: [String: Any] = [:]
            if let nickname = nickname { params["nickname"] = nickname }
            if let gender = gender { params["gender"] = gender }
            if let birthday = birthday { params["birthday"] = birthday }
            if let regionCode = regionCode { params["regionCode"] = regionCode }
            if let regionName = regionName { params["regionName"] = regionName }
            return params
        }
    }
}

/// 账号资料域 API 客户端（11 个接口，含头像上传三段式）
struct AccountProfileAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 获取账号信息
    func getAccountInfo() async -> Result<TspResponse<AccountInfo>, Error> {
        await client.request(AccountProfileEndpoint.getAccountInfo, as: TspResponse<AccountInfo>.self)
    }

    /// 获取账号二维码信息
    func getAccountQrcode() async -> Result<TspResponse<AccountQrcode>, Error> {
        await client.request(AccountProfileEndpoint.getAccountQrcode, as: TspResponse<AccountQrcode>.self)
    }

    // MARK: - 头像上传三段式（IOS-APP-DSN-CR-003）

    /// 申请头像上传凭证（IOS-APP-DSN-CR-003 §5.1）
    func requestAvatarUpload(request: AvatarUploadRequest) async -> Result<AvatarUploadTicket, AvatarUploadError> {
        await withCheckedContinuation { continuation in
            AvatarRemoteAPIClient.shared.requestTicket(request) { result in
                continuation.resume(returning: result)
            }
        }
    }

    /// 预签名直传 JPEG（IOS-APP-DSN-CR-003 §5.2）
    func putAvatarBinary(url: String, data: Data, contentType: String) async -> Result<Void, AvatarUploadError> {
        await withCheckedContinuation { continuation in
            AvatarRemoteAPIClient.shared.uploadBinary(url: url, data: data, contentType: contentType) { result in
                continuation.resume(returning: result)
            }
        }
    }

    /// 确认头像上传（IOS-APP-DSN-CR-003 §5.3）
    func completeAvatarUpload(uploadId: String) async -> Result<AvatarResult, AvatarUploadError> {
        await withCheckedContinuation { continuation in
            AvatarRemoteAPIClient.shared.completeUpload(uploadId: uploadId) { result in
                continuation.resume(returning: result)
            }
        }
    }

    // MARK: - 资料修改

    /// 修改昵称
    func modifyNickname(nickname: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.modifyNickname(nickname: nickname), as: TspResponse<NoReply>.self)
    }

    /// 修改签名简介
    func modifyBio(bio: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.modifyBio(bio: bio), as: TspResponse<NoReply>.self)
    }

    /// 修改性别
    func modifyGender(gender: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.modifyGender(gender: gender), as: TspResponse<NoReply>.self)
    }

    /// 修改生日
    func modifyBirthday(birthday: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.modifyBirthday(birthday: birthday), as: TspResponse<NoReply>.self)
    }

    /// 修改城市
    func modifyCity(city: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.modifyCity(city: city), as: TspResponse<NoReply>.self)
    }

    /// 统一更新用户资料
    /// 头像只允许通过确认端点写入，本接口不再传 avatarUrl（IOS-APP-DSN-CR-003 RD-003-8）
    func updateProfile(nickname: String?,
                       gender: Int?,
                       birthday: String?,
                       regionCode: String?,
                       regionName: String?) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AccountProfileEndpoint.updateProfile(nickname: nickname,
                                                               gender: gender,
                                                               birthday: birthday,
                                                               regionCode: regionCode,
                                                               regionName: regionName),
                          as: TspResponse<NoReply>.self)
    }
}
