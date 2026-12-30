//
//  MallTargetResolverTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
@testable import iov

/// TC-018-2 / TC-018-5：轮播目标矩阵，H5 强制 https，NATIVE 默认拒绝。
final class MallTargetResolverTests: XCTestCase {

    private let resolver = MallTargetResolver()

    func testProductAndTopicTargets() {
        XCTAssertEqual(route(.product("p-1")), .success(.product("p-1")))
        XCTAssertEqual(route(.topic("t-1")), .success(.topic("t-1")))
        XCTAssertEqual(route(.product("  ")), .failure(.unavailable))
        XCTAssertEqual(route(.topic("")), .failure(.unavailable))
    }

    func testH5RequiresAbsoluteHTTPS() {
        XCTAssertEqual(route(.h5(URL(string: "https://cdn.example/a")!)),
                       .success(.web(URL(string: "https://cdn.example/a")!)))
        XCTAssertEqual(route(.h5(URL(string: "http://cdn.example/a")!)), .failure(.insecureURL))
        XCTAssertEqual(route(.h5(URL(string: "ftp://cdn.example/a")!)), .failure(.insecureURL))
    }

    func testNativeRegistryUsesGlobalAppRoutesAndRejectsUnknown() {
        XCTAssertEqual(route(.native(routeCode: "mall.product", params: "productId=p-1")),
                       .success(.native(AppNativeDestination(routeCode: "mall.product",
                                                            params: ["productId": "p-1"]))))
        XCTAssertEqual(route(.native(routeCode: "mall.product", params: "evil=1")),
                       .failure(.unknownRoute))
        XCTAssertEqual(route(.native(routeCode: "mall.other", params: nil)),
                       .failure(.unknownRoute))
    }

    func testNativeRegistryResolvesCustomRegisteredRouteAndParamKeys() {
        let registry = AppNativeRouteRegistry(registrations: [
            AppNativeRouteRegistration(routeCode: "mall.product",
                                       allowedParamKeys: ["productId"]) { params in
                AppNativeDestination(routeCode: "mall.product", params: params)
            }
        ])
        let resolver = MallTargetResolver(nativeRegistry: registry)

        XCTAssertEqual(resolver.resolve(.native(routeCode: "mall.product", params: "productId=p-1")),
                       .success(.native(AppNativeDestination(routeCode: "mall.product",
                                                            params: ["productId": "p-1"]))))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "mall.product", params: "evil=1")),
                       .failure(.unknownRoute))
    }

    func testInvalidTargetIsUnavailable() {
        XCTAssertEqual(route(.invalid), .failure(.unavailable))
    }

    func testMapperMapsTargetDTO() {
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "PRODUCT", refId: "p-1")), .product("p-1"))
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "TOPIC", refId: "t-1")), .topic("t-1"))
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "H5", url: "https://x/a")),
                       .h5(URL(string: "https://x/a")!))
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "H5", url: "http://x/a")), .invalid)
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "NATIVE", routeCode: "r")),
                       .native(routeCode: "r", params: nil))
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "PRODUCT")), .invalid)
        XCTAssertEqual(MallViewStateMapper.target(MallTarget(type: "ALIEN", refId: "x")), .invalid)
        XCTAssertEqual(MallViewStateMapper.target(nil), .invalid)
    }

    private func route(_ target: MallTargetViewState) -> Result<MallRouteCommand, MallTargetResolutionError> {
        return resolver.resolve(target)
    }
}
