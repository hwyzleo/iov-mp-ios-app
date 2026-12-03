//
//  MobileNumberTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-001 on 2026/11/9.
//

import XCTest
@testable import iov

/// TC-001-1：手机号格式化、非法输入
final class MobileNumberTests: XCTestCase {

    func testNormalizationRemovesSpacesAndSymbols() {
        XCTAssertEqual(MobileNumber.normalized("138 0013 8000"), "13800138000")
        XCTAssertEqual(MobileNumber.normalized("138-0013-8000"), "13800138000")
        XCTAssertEqual(MobileNumber.normalized("abc13800138000xyz"), "13800138000")
    }

    func testMainlandMobileValidation() {
        XCTAssertTrue(MobileNumber.isValidMainlandMobile("13800138000"))
        XCTAssertTrue(MobileNumber.isValidMainlandMobile("138 0013 8000"))
        XCTAssertFalse(MobileNumber.isValidMainlandMobile("1380013800"))
        XCTAssertFalse(MobileNumber.isValidMainlandMobile("23800138000"))
        XCTAssertFalse(MobileNumber.isValidMainlandMobile(""))
    }

    func testFormatting() {
        XCTAssertEqual(MobileNumber.formatted("13800138000"), "138 0013 8000")
        XCTAssertEqual(MobileNumber.formatted("138"), "138")
        XCTAssertEqual(MobileNumber.formatted("1380013"), "138 0013")
    }

    func testMaskingKeepsPrefixAndSuffixOnly() {
        let masked = MobileNumber.masked("13800138000")
        XCTAssertEqual(masked, "138****00")
        XCTAssertFalse(masked.contains("001380"))
        XCTAssertEqual(MobileNumber.masked("123"), "***")
    }

    // MARK: - 输入格式化回归（输入卡顿 / 数字被吃掉）

    func testTruncationKeepsFirstElevenDigits() {
        XCTAssertEqual(MobileNumber.limited("1380013800099"), "13800138000")
        XCTAssertEqual(MobileNumber.formatted("1380013800099"), "138 0013 8000")
    }

    func testFormattingIsIdempotentAndLossless() {
        // 格式化结果再次格式化必须不变，且数字一位都不能丢
        for raw in ["", "1", "13", "138", "1380", "138 0013", "138 0013 8000", "1380013800099999"] {
            let once = MobileNumber.formatted(raw)
            XCTAssertEqual(MobileNumber.formatted(once), once, "格式化必须幂等: \(raw)")
            XCTAssertEqual(MobileNumber.normalized(once), MobileNumber.limited(raw), "格式化不得丢数字: \(raw)")
        }
    }

    func testCaretIndexFollowsDigitCount() {
        let text = "138 0013 8000"
        func offset(_ digits: Int) -> Int {
            text.distance(from: text.startIndex, to: MobileNumber.caretIndex(in: text, afterDigits: digits))
        }
        XCTAssertEqual(offset(0), 0)
        XCTAssertEqual(offset(3), 3, "光标应落在分隔空格之前")
        XCTAssertEqual(offset(4), 5)
        XCTAssertEqual(offset(7), 8)
        XCTAssertEqual(offset(11), text.count)
        XCTAssertEqual(offset(99), text.count)
    }
}
