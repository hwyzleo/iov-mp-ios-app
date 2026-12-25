//
//  ServiceServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// 服务页只读服务协议（Intent 只依赖该协议，测试注入可控替身）。
///
/// 只保留 Protocol + Real 实现，严禁 mock 成功实现；
/// 失败统一为 `ServiceFailure`，回退逻辑集中在生产实现。
protocol ServiceServiceProtocol {
    /// 当前命中上下文（登录态 / 账号 / 受控上下文；缓存键与迟到响应校验共用）
    var currentContext: ServicePageContext { get }

    /// 加载当前服务页。
    /// - Parameters:
    ///   - ifNoneMatch: 显式 ETag；传 nil 时由服务层按同上下文缓存自动派生（含动态组件禁用 304）
    ///   - completion: 结果（回退缓存 / 默认配置时返回成功但携带 failure 供非阻塞提示）
    func loadCurrentPage(ifNoneMatch: String?,
                         completion: @escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void)
}

extension ServiceServiceProtocol {
    func loadCurrentPage(completion: @escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void) {
        loadCurrentPage(ifNoneMatch: nil, completion: completion)
    }
}
