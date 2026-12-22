//
//  VehicleBodyService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  车体图解析服务（IOS-APP-DSN-CR-021 §29.6）
//
//  - 定位优先级：configurationCode > modelCode + bodyColorOptionCode > 不发请求；
//  - 成功判据：`TspResponse.code == "000000"`（与 MDM `ApiResponse.ok` 一致）；
//    `812151 / 812154 / 812155` 与其他非成功码一律 `.fallback`，日志只记 code；
//  - 任何失败（网络 / 超时 / 解码 / 无可用资产）回调 `.fallback`，**绝不抛错**；
//  - 选图唯一入口为 `VehicleBodyRenderSelector`；成功后写清单缓存与车辆索引。
//

import Foundation
import Kingfisher

protocol VehicleBodyServiceProtocol {
    /// 先读缓存：命中且定位签名一致时回调可选图片地址，未命中回调 nil（不发起网络请求）
    func cachedBodyImage(for vehicleId: String,
                         locator: VehicleBodyLocator,
                         completion: @escaping (String?) -> Void)

    /// 解析车体图；任何失败都回调 `.fallback`，绝不抛错
    func resolveBodyRender(vehicle: VehicleBodyLocator,
                           vehicleId: String?,
                           completion: @escaping (BodyImageResult) -> Void)
}

enum VehicleBodyServiceError: Error {
    /// 定位维度不足（c 路径，不发请求）
    case unresolvableLocator
}

final class RealVehicleBodyService: VehicleBodyServiceProtocol {

    /// MDM 成功码（`ApiResponse.ok` → `"000000"`；设计文本的 `"0"` 与已发布契约不符）
    static let successCode = "000000"

    typealias Fetch = (VehicleBodyLocator,
                       @escaping (Result<TspResponse<VehicleBodyResolveResponse>, Error>) -> Void) -> Void

    private let fetch: Fetch
    private let cache: VehicleBodyCache

    init(cache: VehicleBodyCache = .shared,
         api: VehicleBodyAPI = AppDependencies.shared.vehicleBodyAPI,
         fetch: Fetch? = nil) {
        self.cache = cache
        self.fetch = fetch ?? { locator, completion in
            guard let request = locator.request else {
                completion(.failure(VehicleBodyServiceError.unresolvableLocator))
                return
            }
            Task { @MainActor in
                let result = await api.resolveVehicleBody(request.parameters)
                completion(result)
            }
        }
    }

    func cachedBodyImage(for vehicleId: String,
                         locator: VehicleBodyLocator,
                         completion: @escaping (String?) -> Void) {
        guard locator.isResolvable else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        cache.cachedBodyImage(for: vehicleId, locator: locator, completion: completion)
    }

    func resolveBodyRender(vehicle: VehicleBodyLocator,
                           vehicleId: String?,
                           completion: @escaping (BodyImageResult) -> Void) {
        // c) 定位不足：不发请求，直接回退
        guard vehicle.isResolvable else {
            complete(.fallback, completion)
            return
        }
        fetch(vehicle) { [weak self] result in
            guard let self else {
                self?.complete(.fallback, completion)
                return
            }
            switch result {
            case let .failure(error):
                SafeLog.log("车体图解析失败:", String(describing: error))
                self.complete(.fallback, completion)

            case let .success(response):
                guard response.code == Self.successCode else {
                    // 812151 / 812154 / 812155 等：只记 code，不打印响应体
                    SafeLog.log("车体图解析业务码:", response.code)
                    self.complete(.fallback, completion)
                    return
                }
                guard let data = response.data,
                      let assets = data.manifest?.assets,
                      !assets.isEmpty,
                      let asset = VehicleBodyRenderSelector.select(from: assets,
                                                                  variantCode: vehicle.variantCode),
                      let imageUrl = asset.imageUrl,
                      VehicleBodyImageURL.isValid(imageUrl) else {
                    // 无可用资产 / 图片地址非法 → 回退（不伪造、不用 downloadUrl 或包内路径）
                    self.complete(.fallback, completion)
                    return
                }
                SafeLog.log("车体图选图:", asset.assetId.map { String($0) } ?? "-",
                            asset.stateCode ?? "-",
                            data.packageInfo?.packageVersion.map { String($0) } ?? "-")
                self.invalidateImageCacheIfPackageChanged(response: data, vehicleId: vehicleId, imageUrl: imageUrl)
                self.cache.store(response: data, vehicleId: vehicleId, locator: vehicle)
                self.complete(.loaded(imageUrl), completion)
            }
        }
    }

    /// 服务端换包（`packageId + packageVersion + sha256` 变化）时，清掉该图片的 Kingfisher 缓存：
    /// 运营重传车体图后即使 `imageUrl` 不变，也不得继续展示旧位图。
    private func invalidateImageCacheIfPackageChanged(response: VehicleBodyResolveResponse,
                                                     vehicleId: String?,
                                                     imageUrl: String) {
        guard let package = response.packageInfo,
              let newKey = VehicleBodyCache.cacheKey(packageId: package.packageId,
                                                     packageVersion: package.packageVersion,
                                                     sha256: package.sha256) else {
            return
        }
        let previousKey = vehicleId.flatMap { cache.currentEntry(for: $0)?.key }
        guard previousKey != newKey else { return }
        ImageCache.default.removeImage(forKey: imageUrl)
    }

    private func complete(_ result: BodyImageResult, _ completion: @escaping (BodyImageResult) -> Void) {
        if Thread.isMainThread {
            completion(result)
        } else {
            DispatchQueue.main.async { completion(result) }
        }
    }
}
