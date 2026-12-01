import XCTest
import Foundation

// DailyUsageStore.makeUsage 回归测试。
// 同一份算例另见 DailyUsageStore.runSelfCheck()（DEBUG 自检兜底），改算法时两边同步。
final class DailyUsageTests: XCTestCase {
    private let G: Int64 = 1024 * 1024 * 1024

    func testNormal() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-11-02", curRemain: 48 * G, prevID: "2026-11-01", prevRemain: 50 * G)
        XCTAssertEqual(u?.usedBytes, 2 * G)
        XCTAssertEqual(u?.isEstimate, false)
        XCTAssertEqual(u?.isReset, false)
        XCTAssertEqual(u?.isMonthlyReset, false)
    }

    func testGapEstimate() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-11-04", curRemain: 44 * G, prevID: "2026-11-01", prevRemain: 50 * G)
        XCTAssertEqual(u?.usedBytes, 6 * G)
        XCTAssertEqual(u?.isEstimate, true)
        XCTAssertEqual(u?.isMonthlyReset, false)
    }

    func testRecharge() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-11-02", curRemain: 60 * G, prevID: "2026-11-01", prevRemain: 10 * G)
        XCTAssertEqual(u?.usedBytes, 0)
        XCTAssertEqual(u?.isReset, true)
        XCTAssertEqual(u?.isMonthlyReset, false)
        XCTAssertEqual(u?.resetGainBytes, 50 * G)
    }

    func testFirstDayNoBaseline() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-11-01", curRemain: 50 * G, prevID: nil, prevRemain: nil)
        XCTAssertNil(u?.usedBytes)
        XCTAssertEqual(u?.isMonthlyReset, false)
    }

    func testCrossMonthSingleSnapshot() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-12-01", curRemain: 79 * G, prevID: "2026-11-30", prevRemain: 20 * G)
        XCTAssertNil(u?.usedBytes)
        XCTAssertEqual(u?.isReset, false)
        XCTAssertEqual(u?.isMonthlyReset, true)
    }

    func testCrossMonthIntraday() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-12-01", curRemain: 79 * G, curFirstRemain: 80 * G, samples: 12, prevID: "2026-11-30", prevRemain: 20 * G)
        XCTAssertEqual(u?.usedBytes, 1 * G)
        XCTAssertEqual(u?.isReset, false)
        XCTAssertEqual(u?.isMonthlyReset, true)
    }

    func testCrossMonthZeroUsage() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-12-01", curRemain: 80 * G, curFirstRemain: 80 * G, samples: 5, prevID: "2026-11-30", prevRemain: 20 * G)
        XCTAssertEqual(u?.usedBytes, 0)
        XCTAssertEqual(u?.isReset, false)
        XCTAssertEqual(u?.isMonthlyReset, true)
    }

    func testCrossMonthRecharge() {
        let u = DailyUsageStore.makeUsage(dayID: "2026-12-01", curRemain: 85 * G, curFirstRemain: 79 * G, samples: 4, prevID: "2026-11-30", prevRemain: 20 * G)
        XCTAssertEqual(u?.usedBytes, 0)
        XCTAssertEqual(u?.isReset, true)
        XCTAssertEqual(u?.isMonthlyReset, true)
        XCTAssertEqual(u?.resetGainBytes, 6 * G)
    }

    func testPreviousIDBinarySearch() {
        XCTAssertEqual(
            DailyUsageStore.previousID(before: "2026-11-03", in: ["2026-11-01", "2026-11-02", "2026-11-04"]),
            "2026-11-02")
        XCTAssertNil(DailyUsageStore.previousID(before: "2026-11-01", in: ["2026-11-01", "2026-11-02"]))
        XCTAssertNil(DailyUsageStore.previousID(before: "2026-11-01", in: []))
    }

    func testInvalidDayIDRejected() {
        XCTAssertNil(DailyUsageStore.date("not-a-date"))
        XCTAssertNil(DailyUsageStore.date("2026-13-99"))
        XCTAssertFalse(DailyUsageStore.isValidDayID("2026-13-99"))
    }
}
