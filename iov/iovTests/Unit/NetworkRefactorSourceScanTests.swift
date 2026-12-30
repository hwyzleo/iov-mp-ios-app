//
//  NetworkRefactorSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import XCTest
@testable import iov

/// IOS-APP-DSN-CR-036：网络层按域拆分 / 依赖注入 / RxSwift 移除的工程卫生扫描
final class NetworkRefactorSourceScanTests: XCTestCase {

    private static let workspaceRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根（含 Podfile）
    }()

    private static let appSourceRoot = workspaceRoot.appendingPathComponent("iov")

    private func appSources() throws -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(at: Self.appSourceRoot,
                                                              includingPropertiesForKeys: nil) else {
            XCTFail("无法枚举 App 源码目录")
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result[url.path] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }

    func testTspApiIsDeleted() {
        let legacy = Self.appSourceRoot.appendingPathComponent("Data/Http/TspApi.swift")
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path), "TspApi.swift 必须删除")
    }

    func testFourteenDomainAPIClientsExist() throws {
        let apiRoot = Self.appSourceRoot.appendingPathComponent("Data/Http/API")
        let files = try FileManager.default.contentsOfDirectory(atPath: apiRoot.path)
            .filter { $0.hasSuffix(".swift") }
        let expected: Set<String> = [
            "AuthAPI.swift", "AccountProfileAPI.swift", "OrderAPI.swift", "ExploreAPI.swift",
            "VehicleBindingAPI.swift", "MallAPI.swift", "RemoteControlAPI.swift", "PushAPI.swift",
            "VehicleBodyAPI.swift", "MessageAPI.swift", "CommunityAPI.swift", "PointsAPI.swift",
            "CrmAPI.swift", "ServiceAPI.swift", "FeedbackAPI.swift", "AfterSalesAPI.swift",
            "AppVersionAPI.swift"
        ]
        XCTAssertEqual(Set(files), expected, "必须为 17 个分域 API 客户端（CR-036 12 个 + CR-043 CRM + CR-044 Service + CR-046 Feedback + CR-048 AfterSales + CR-049 AppVersion）")
    }

    func testAppDependenciesAssemblesAllDomainAPIs() throws {
        let deps = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Data/Http/AppDependencies.swift"), encoding: .utf8)
        for property in ["apiClient", "authAPI", "accountProfileAPI", "orderAPI", "exploreAPI",
                         "vehicleBindingAPI", "mallAPI", "remoteControlAPI", "pushAPI",
                         "vehicleBodyAPI", "messageAPI", "communityAPI", "pointsAPI", "crmAPI",
                         "serviceAPI", "feedbackAPI", "feedbackService",
                         "afterSalesAPI", "afterSalesService", "appVersionAPI", "appVersionService"] {
            XCTAssertTrue(deps.contains("let \(property):"), "组合根必须装配 \(property)")
        }
    }

    func testNoRxSwiftDependencyOrImport() throws {
        let podfile = try String(contentsOf: Self.workspaceRoot.appendingPathComponent("Podfile"), encoding: .utf8)
        XCTAssertFalse(podfile.contains("RxSwift"), "Podfile 必须移除 RxSwift")
        let lock = try String(contentsOf: Self.workspaceRoot.appendingPathComponent("Podfile.lock"), encoding: .utf8)
        XCTAssertFalse(lock.contains("RxSwift"), "Podfile.lock 必须移除 RxSwift")
        for (path, content) in try appSources() {
            XCTAssertFalse(content.contains("import RxSwift"), "\(path) 仍导入 RxSwift")
        }
    }

    func testNoStaticNetworkProviderOrLegacyTspApiReferences() throws {
        for (path, content) in try appSources() {
            XCTAssertFalse(content.contains("networkManagerProvider"), "\(path) 仍保留 static var 硬替换")
            XCTAssertFalse(content.contains("TspApi."), "\(path) 仍引用已删除的 TspApi")
            XCTAssertFalse(content.contains("TspApi("), "\(path) 仍引用已删除的 TspApi")
        }
    }

    func testUserManagerExposesNoObservableSignatures() throws {
        let userManager = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Utils/UserManager.swift"), encoding: .utf8)
        XCTAssertFalse(userManager.contains("Observable<"), "UserManager 不得保留 RxSwift Observable 返回值")
        let appState = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("AppGlobalState.swift"), encoding: .utf8)
        XCTAssertFalse(appState.contains("import RxSwift"), "AppGlobalState 不得导入 RxSwift")
    }
}
