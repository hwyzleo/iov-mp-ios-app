//
//  CommunityProfileOverlayTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//
//  TC-023-4（IOS-APP-DSN-CR-023 §5 / §7）：字段映射与「成功覆盖、失败保留」策略。
//

import XCTest
@testable import iov

final class CommunityProfileOverlayTests: XCTestCase {

    // MARK: - 字段映射

    func testStatsMappingFollowsDesign() {
        let profile = makeCommProfile(postCount: 7, followerCount: 11, followeeCount: 13, favoriteCount: 17)

        let stats = CommunityProfileStats(profile: profile)

        XCTAssertEqual(stats.followingCount, 13, "followeeCount（关注）→ followingCount")
        XCTAssertEqual(stats.followerCount, 11, "followerCount（粉丝）→ followerCount")
        XCTAssertEqual(stats.postCount, 7, "postCount（发布）→ postCount")
        XCTAssertEqual(stats.collectionCount, 17, "favoriteCount（收藏）→ collectionCount")
    }

    func testNegativeCountsAreNormalizedToZero() {
        let profile = makeCommProfile(postCount: -1, followerCount: -2, followeeCount: -3, favoriteCount: -4)

        let stats = CommunityProfileStats(profile: profile)

        XCTAssertEqual(stats, CommunityProfileStats(followingCount: 0, followerCount: 0, postCount: 0, collectionCount: 0))
    }

    func testOverflowIsClampedToIntMax() {
        XCTAssertEqual(CommunityProfileStats.normalize(Int64.max), Int.max)
        XCTAssertEqual(CommunityProfileStats.normalize(0), 0)
        XCTAssertEqual(CommunityProfileStats.normalize(42), 42)
    }

    // MARK: - 覆盖策略

    func testSuccessfulRefreshAppliesStatsOnce() {
        let service = CommProfileStubService(handler: { _ in
            .success(makeCommProfile(postCount: 1, followerCount: 2, followeeCount: 3, favoriteCount: 4))
        })
        var applied: [CommunityProfileStats] = []
        let loader = makeCommLoader(service: service, applied: { applied.append($0) })

        let expectation = expectation(description: "refresh")
        let started = loader.refresh { result in
            XCTAssertEqual(try? result.get(), CommunityProfileStats(followingCount: 3,
                                                                   followerCount: 2,
                                                                   postCount: 1,
                                                                   collectionCount: 4))
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
        XCTAssertTrue(started)
        XCTAssertEqual(applied.count, 1)
        XCTAssertEqual(service.requestedUserIds, ["user-1"])
    }

    func testFailedRefreshKeepsPreviousValues() {
        let service = CommProfileStubService(handler: { _ in .failure(.network) })
        var applied: [CommunityProfileStats] = []
        let loader = makeCommLoader(service: service, applied: { applied.append($0) })

        let expectation = expectation(description: "refresh failure")
        loader.refresh { result in
            XCTAssertEqual(result.failureValue, .network)
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
        XCTAssertTrue(applied.isEmpty, "失败不得覆盖本地统计")
    }

    func testUnauthorizedRefreshKeepsPreviousValues() {
        let service = CommProfileStubService(handler: { _ in .failure(.unauthorized) })
        var applied: [CommunityProfileStats] = []
        let loader = makeCommLoader(service: service, applied: { applied.append($0) })

        let expectation = expectation(description: "unauthorized")
        loader.refresh { _ in expectation.fulfill() }

        wait(for: [expectation], timeout: 2)
        XCTAssertTrue(applied.isEmpty)
    }

    // MARK: - 无登录用户 / 单飞

    func testNoUserIdSkipsRequest() {
        let service = CommProfileStubService()
        var applied: [CommunityProfileStats] = []
        let loader = makeCommLoader(service: service, userId: nil, applied: { applied.append($0) })

        let started = loader.refresh()

        XCTAssertFalse(started)
        XCTAssertTrue(service.requestedUserIds.isEmpty, "无登录用户不得发请求")
        XCTAssertTrue(applied.isEmpty)
    }

    func testBlankUserIdSkipsRequest() {
        let service = CommProfileStubService()
        let loader = makeCommLoader(service: service, userId: "   ")

        XCTAssertFalse(loader.refresh())
        XCTAssertTrue(service.requestedUserIds.isEmpty)
    }

    func testRefreshInFlightIsSingleFlight() {
        let service = CommProfileStubService(handler: nil)
        let loader = makeCommLoader(service: service)

        XCTAssertTrue(loader.refresh())
        XCTAssertFalse(loader.refresh(), "在途请求期间重复触发必须被忽略")
        XCTAssertEqual(service.requestedUserIds.count, 1)

        service.finish(.success(makeCommProfile()))
        XCTAssertFalse(service.hasPendingRequest)

        // 完成后允许再次刷新
        XCTAssertTrue(loader.refresh())
        XCTAssertEqual(service.requestedUserIds.count, 2)
        service.finish(.failure(.invalidResponse))
    }

    func testFailureReleasesSingleFlight() {
        let service = CommProfileStubService(handler: { _ in .failure(.invalidResponse) })
        let loader = makeCommLoader(service: service)

        let expectation = expectation(description: "first")
        loader.refresh { _ in expectation.fulfill() }
        wait(for: [expectation], timeout: 2)

        XCTAssertTrue(loader.refresh(), "失败后必须释放单飞标记，允许下次进入页面重试")
        XCTAssertEqual(service.requestedUserIds.count, 2)
    }
}
