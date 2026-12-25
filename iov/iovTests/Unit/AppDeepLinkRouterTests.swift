//
//  AppDeepLinkRouterTests.swift
//  iovTests
//
//  Created by iov on 2026/12/16.
//

import XCTest
@testable import iov

final class AppDeepLinkRouterTests: XCTestCase {

    private var router: AppDeepLinkRouter { .production }

    // MARK: - 合法深链

    func testMarketingIndex() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.index")!),
                       .success(.marketing(.index)))
    }

    func testOrderDetail() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://order.detail?orderNo=VSO-1")!),
                       .success(.marketing(.orderDetail(orderNo: "VSO-1"))))
    }

    func testCommunityRoutes() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://community.post?postId=p1")!),
                       .success(.community(.communityPost(postId: "p1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://community.group?groupId=g1")!),
                       .success(.community(.communityGroup(groupId: "g1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://community.activity?activityId=a1")!),
                       .success(.community(.activity(activityId: "a1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://community.article?articleId=a1&revisionId=r1")!),
                       .success(.community(.article(articleId: "a1", revisionId: "r1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://community.user?userId=u1")!),
                       .success(.community(.userProfile(userId: "u1"))))
    }

    func testMallRoutes() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://mall.product?productId=p1")!),
                       .success(.mall(.product(productId: "p1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://mall.topic?topicId=t1")!),
                       .success(.mall(.topic(topicId: "t1"))))
    }

    func testMyRoutes() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://my.message")!),
                       .success(.my(.message)))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://my.points")!),
                       .success(.my(.myPoints)))
    }

    // MARK: - 预约试驾（CR-043）

    func testTestDriveAppointmentDeepLink() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.testdrive.appointment?appointmentNo=cta_1")!),
                       .success(.my(.testDriveAppointmentDetail(appointmentNo: "cta_1"))))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://MARKETING.TESTDRIVE.APPOINTMENT?AppointmentNo=cta_1")!),
                       .success(.my(.testDriveAppointmentDetail(appointmentNo: "cta_1"))))
    }

    func testTestDriveAppointmentDeepLinkRejectsMissingOrExtraParams() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.testdrive.appointment")!),
                       .failure(.invalidParameters))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.testdrive.appointment?appointmentNo=")!),
                       .failure(.invalidParameters))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.testdrive.appointment?appointmentNo=cta_1&extra=x")!),
                       .failure(.invalidParameters))
    }

    // MARK: - 形态与大小写

    func testPathForm() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp:///order.detail?orderNo=VSO-1")!),
                       .success(.marketing(.orderDetail(orderNo: "VSO-1"))))
    }

    func testCaseInsensitiveRouteCodeAndParams() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://ORDER.DETAIL?OrderNo=VSO-1")!),
                       .success(.marketing(.orderDetail(orderNo: "VSO-1"))))
    }

    // MARK: - 拒绝

    func testUnsupportedScheme() {
        XCTAssertEqual(router.resolve(URL(string: "https://example.com/order")!),
                       .failure(.unsupportedScheme))
    }

    func testUnsupportedRoute() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://unknown.route")!),
                       .failure(.unsupportedRoute))
    }

    func testInvalidParameterKey() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://order.detail?orderNo=VSO-1&extra=x")!),
                       .failure(.invalidParameters))
    }

    func testMissingRequiredParameter() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://order.detail")!),
                       .failure(.invalidParameters))
        XCTAssertEqual(router.resolve(URL(string: "iovapp://order.detail?orderNo=")!),
                       .failure(.invalidParameters))
    }

    func testParameterlessRouteRejectsParams() {
        XCTAssertEqual(router.resolve(URL(string: "iovapp://marketing.index?orderNo=x")!),
                       .failure(.invalidParameters))
    }
}
