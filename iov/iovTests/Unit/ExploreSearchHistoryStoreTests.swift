//
//  ExploreSearchHistoryStoreTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
@testable import iov

/// TC-031-5：本地搜索历史（上限 10 / 去重 / 清空 / 归一）。
final class ExploreSearchHistoryStoreTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!
    private var store: ExploreSearchHistoryStore!

    override func setUp() {
        super.setUp()
        (defaults, suiteName) = makeTemporaryUserDefaults()
        store = ExploreSearchHistoryStore(defaults: defaults, storageKey: "history")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        store = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testRecordKeepsMostRecentFirst() {
        store.record("露营")
        store.record("雪地")

        XCTAssertEqual(store.load(), ["雪地", "露营"])
    }

    func testDuplicateKeywordMovesToFrontCaseInsensitively() {
        store.record("Camping")
        store.record("露营")
        store.record("camping")

        XCTAssertEqual(store.load(), ["camping", "露营"])
    }

    func testHistoryIsCappedAtTen() {
        for index in 0..<12 {
            store.record("关键词\(index)")
        }

        let history = store.load()
        XCTAssertEqual(history.count, ExploreSearchHistoryStore.maxCount)
        XCTAssertEqual(history.first, "关键词11")
        XCTAssertEqual(history.last, "关键词2")
    }

    func testBlankAndOverlongKeywordsAreRejected() {
        store.record("   ")
        store.record("")
        store.record(String(repeating: "长", count: RealExploreService.searchKeywordMaxLength + 1))

        XCTAssertTrue(store.load().isEmpty)
    }

    func testKeywordIsTrimmedBeforeStoring() {
        store.record("  露营  ")

        XCTAssertEqual(store.load(), ["露营"])
    }

    func testClearRemovesAllEntries() {
        store.record("露营")
        store.record("雪地")

        XCTAssertTrue(store.clear().isEmpty)
        XCTAssertTrue(store.load().isEmpty)
    }

    func testLegacyCorruptValuesAreNormalized() {
        defaults.set(["露营", "  露营 ", "", 123, "雪地"] as [Any], forKey: "history")

        XCTAssertEqual(store.load(), ["露营", "雪地"])
    }
}
