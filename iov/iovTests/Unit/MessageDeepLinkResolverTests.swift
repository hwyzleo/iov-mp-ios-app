//
//  MessageDeepLinkResolverTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import XCTest
@testable import iov

/// TC-022-7：deepLink 白名单（https / iovapp://），非法/空不跳转、不崩溃。
final class MessageDeepLinkResolverTests: XCTestCase {

    func testHTTPSPasses() {
        let url = MessageDeepLinkResolver.resolve("https://example.com/message/1?from=push")

        XCTAssertEqual(url?.scheme, "https")
        XCTAssertEqual(url?.host, "example.com")
    }

    func testUppercaseSchemePasses() {
        XCTAssertNotNil(MessageDeepLinkResolver.resolve("HTTPS://Example.com/a"))
    }

    func testIovAppSchemePasses() {
        XCTAssertNotNil(MessageDeepLinkResolver.resolve("iovapp://message/detail?id=1"))
        XCTAssertNotNil(MessageDeepLinkResolver.resolve("iovapp://message"))
        XCTAssertNotNil(MessageDeepLinkResolver.resolve("iovapp:///message/detail"))
    }

    func testTrimsSurroundingWhitespace() {
        XCTAssertNotNil(MessageDeepLinkResolver.resolve("  https://example.com/a  "))
    }

    func testRejectsNonWhitelistedSchemes() {
        XCTAssertNil(MessageDeepLinkResolver.resolve("http://example.com/a"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("javascript:alert(1)"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("file:///etc/passwd"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("iovappx://message"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("tel:10086"))
    }

    func testRejectsEmptyAndMalformed() {
        XCTAssertNil(MessageDeepLinkResolver.resolve(nil))
        XCTAssertNil(MessageDeepLinkResolver.resolve(""))
        XCTAssertNil(MessageDeepLinkResolver.resolve("   "))
        XCTAssertNil(MessageDeepLinkResolver.resolve("https://"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("https:///only/path"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("iovapp://"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("iovapp:///"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("https://exa mple.com/a"))
        XCTAssertNil(MessageDeepLinkResolver.resolve("not a url"))
    }

    func testWhitelistSingleSource() {
        XCTAssertEqual(MessageDeepLinkResolver.allowedSchemes, ["https", "iovapp"])
    }
}
