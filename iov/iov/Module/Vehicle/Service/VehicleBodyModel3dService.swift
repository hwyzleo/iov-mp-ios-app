//
//  VehicleBodyModel3dService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  爱车页 3D 车模解析与 usdz 下载服务（IOS-APP-DSN-CR-037 §45.4）
//
//  - 定位优先级复用 CR-021：configurationCode 非空只传它 → modelCode+bodyColorOptionCode 显式 →
//    否则不发请求 = 无 3D；
//  - resolve 失败（无 ACTIVE / 仅 glb / 812xxx / 网络 / 解码）一律 `.unavailable`，不抛错；
//  - usdz 下载走文件缓存（键 model3d-{model3dId}-{version}-{sha256}）；
//    downloadUrl 短期凭证过期或下载失败时按 model3dId 重签一次并重下；
//  - 无 mock 成功实现。
//

import Foundation

protocol VehicleBodyModel3dServiceProtocol {
    /// 解析 3D 可用性：任何失败都回调 `.unavailable`，绝不抛错
    func resolveAvailability(vehicle: VehicleBodyLocator,
                             completion: @escaping (BodyModel3dAvailability) -> Void)

    /// 下载 / 读取缓存 usdz：缓存命中直接 `.loaded(localURL)`；失败回调 `.error`
    func downloadUsdz(for availability: BodyModel3dAvailability,
                      completion: @escaping (BodyModel3dDownloadState) -> Void)
}

enum VehicleBodyModel3dServiceError: Error {
    case unresolvedLocator
    case invalidDownloadURL
    case emptyDownload
    case httpStatus(Int)
}

final class RealVehicleBodyModel3dService: VehicleBodyModel3dServiceProtocol {

    static let successCode = "000000"

    typealias ResolveFetch = (VehicleBodyLocator,
                              @escaping (Result<TspResponse<VehicleBodyModel3dBean>, Error>) -> Void) -> Void
    typealias ReissueFetch = (String,
                              @escaping (Result<TspResponse<VehicleBodyModel3dBean>, Error>) -> Void) -> Void
    typealias DownloadFetch = (URL,
                               @escaping (Result<Data, Error>) -> Void) -> Void

    private let resolveFetch: ResolveFetch
    private let reissueFetch: ReissueFetch
    private let downloadFetch: DownloadFetch
    private let cache: VehicleBodyModel3dCache
    private let now: () -> Date

    init(api: VehicleBodyAPI = AppDependencies.shared.vehicleBodyAPI,
         cache: VehicleBodyModel3dCache = .shared,
         now: @escaping () -> Date = Date.init,
         resolveFetch: ResolveFetch? = nil,
         reissueFetch: ReissueFetch? = nil,
         downloadFetch: DownloadFetch? = nil) {
        self.cache = cache
        self.now = now
        self.resolveFetch = resolveFetch ?? { locator, completion in
            Task { @MainActor in
                let parameters = locator.model3dRequest ?? [:]
                let result = await api.resolveVehicleBodyModel3d(parameters)
                completion(result)
            }
        }
        self.reissueFetch = reissueFetch ?? { model3dId, completion in
            Task { @MainActor in
                let result = await api.reissueVehicleBodyModel3d(model3dId: model3dId)
                completion(result)
            }
        }
        self.downloadFetch = downloadFetch ?? { url, completion in
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error {
                    completion(.failure(error))
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    completion(.failure(VehicleBodyModel3dServiceError.httpStatus(http.statusCode)))
                    return
                }
                guard let data, !data.isEmpty else {
                    completion(.failure(VehicleBodyModel3dServiceError.emptyDownload))
                    return
                }
                completion(.success(data))
            }.resume()
        }
    }

    // MARK: - resolve

    func resolveAvailability(vehicle: VehicleBodyLocator,
                             completion: @escaping (BodyModel3dAvailability) -> Void) {
        guard vehicle.model3dRequest != nil else {
            deliver(.unavailable, completion)
            return
        }
        resolveFetch(vehicle) { [weak self] result in
            guard self != nil else {
                Self.deliverStatic(.unavailable, completion)
                return
            }
            switch result {
            case let .failure(error):
                SafeLog.log("3D车模解析失败:", String(describing: error))
                Self.deliverStatic(.unavailable, completion)

            case let .success(response):
                guard response.code == Self.successCode else {
                    // 812159 / 812161 / 812162 / 812154 等：只记 code，不打印响应体
                    SafeLog.log("3D车模解析业务码:", response.code)
                    Self.deliverStatic(.unavailable, completion)
                    return
                }
                guard let data = response.data,
                      let asset = BodyModel3dAssetMapper.asset(from: data) else {
                    // 无 ACTIVE / 仅 glb / usdz 非法：不展示入口
                    Self.deliverStatic(.unavailable, completion)
                    return
                }
                Self.deliverStatic(.available(asset), completion)
            }
        }
    }

    // MARK: - download

    func downloadUsdz(for availability: BodyModel3dAvailability,
                      completion: @escaping (BodyModel3dDownloadState) -> Void) {
        guard case let .available(asset) = availability,
              let key = VehicleBodyModel3dCache.cacheKey(model3dId: asset.model3dId,
                                                         version: asset.version,
                                                         sha256: asset.sha256) else {
            deliver(.error, completion)
            return
        }
        if let cached = cache.cachedFileURL(forKey: key) {
            deliver(.loaded(cached), completion)
            return
        }
        if isExpired(asset) {
            reissueAndDownload(asset: asset, completion: completion)
            return
        }
        downloadAndStore(asset: asset) { [weak self] outcome in
            guard let self else {
                Self.deliverStatic(.error, completion)
                return
            }
            switch outcome {
            case .success(let url):
                Self.deliverStatic(.loaded(url), completion)
            case .failure:
                // 凭证可能已失效：按 model3dId 重签一次后重下
                self.reissueAndDownload(asset: asset, completion: completion)
            }
        }
    }

    private func isExpired(_ asset: BodyModel3dAsset) -> Bool {
        guard let expiresAt = asset.downloadExpiresAt else { return false }
        return expiresAt <= now()
    }

    /// 重签（`GET /models3d/{id}`）后按新的短期下载地址重下一次；仍失败 → `.error`
    private func reissueAndDownload(asset: BodyModel3dAsset,
                                    completion: @escaping (BodyModel3dDownloadState) -> Void) {
        reissueFetch(asset.model3dId) { [weak self] result in
            guard let self else {
                Self.deliverStatic(.error, completion)
                return
            }
            guard case let .success(response) = result,
                  response.code == Self.successCode,
                  let data = response.data,
                  let refreshed = BodyModel3dAssetMapper.asset(from: data),
                  refreshed.model3dId == asset.model3dId else {
                SafeLog.log("3D车模重签失败:", asset.model3dId)
                Self.deliverStatic(.error, completion)
                return
            }
            if let key = VehicleBodyModel3dCache.cacheKey(model3dId: refreshed.model3dId,
                                                          version: refreshed.version,
                                                          sha256: refreshed.sha256),
               let cached = self.cache.cachedFileURL(forKey: key) {
                Self.deliverStatic(.loaded(cached), completion)
                return
            }
            self.downloadAndStore(asset: refreshed) { outcome in
                switch outcome {
                case .success(let url):
                    Self.deliverStatic(.loaded(url), completion)
                case .failure:
                    Self.deliverStatic(.error, completion)
                }
            }
        }
    }

    private func downloadAndStore(asset: BodyModel3dAsset,
                                  completion: @escaping (Result<URL, Error>) -> Void) {
        guard let url = URL(string: asset.usdzDownloadUrl),
              VehicleBodyModel3dURL.isValid(asset.usdzDownloadUrl) else {
            completion(.failure(VehicleBodyModel3dServiceError.invalidDownloadURL))
            return
        }
        guard let key = VehicleBodyModel3dCache.cacheKey(model3dId: asset.model3dId,
                                                         version: asset.version,
                                                         sha256: asset.sha256) else {
            completion(.failure(VehicleBodyModel3dServiceError.invalidDownloadURL))
            return
        }
        downloadFetch(url) { [weak self] result in
            guard let self else {
                completion(.failure(VehicleBodyModel3dServiceError.emptyDownload))
                return
            }
            switch result {
            case let .success(data):
                guard let stored = self.cache.store(data: data, forKey: key) else {
                    completion(.failure(VehicleBodyModel3dServiceError.emptyDownload))
                    return
                }
                completion(.success(stored))
            case let .failure(error):
                completion(.failure(error))
            }
        }
    }

    // MARK: - 主线程回调

    private func deliver(_ state: BodyModel3dAvailability,
                         _ completion: @escaping (BodyModel3dAvailability) -> Void) {
        Self.deliverStatic(state, completion)
    }

    private func deliver(_ state: BodyModel3dDownloadState,
                         _ completion: @escaping (BodyModel3dDownloadState) -> Void) {
        Self.deliverStatic(state, completion)
    }

    private static func deliverStatic<T>(_ value: T, _ completion: @escaping (T) -> Void) {
        if Thread.isMainThread {
            completion(value)
        } else {
            DispatchQueue.main.async { completion(value) }
        }
    }
}
