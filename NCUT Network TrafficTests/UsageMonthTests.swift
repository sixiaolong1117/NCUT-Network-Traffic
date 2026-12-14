import XCTest
import Foundation

final class UsageMonthTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    func testLeapYearAndYearBoundary() throws {
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 1, day: 31)))
        let january = UsageMonth(containing: date, calendar: calendar)
        XCTAssertEqual(january.leadingBlanks, 0)
        XCTAssertEqual(january.shifted(-1).id, "2023-12")
        XCTAssertEqual(january.shifted(1).count, 29)
        XCTAssertEqual(january.shifted(1).leadingBlanks, 3)
        XCTAssertEqual(january.shifted(13).count, 28)
        XCTAssertEqual(january.shifted(1).shifted(-1).id, january.id)
    }

    func testSundayStartWithSixRows() throws {
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let month = UsageMonth(containing: date, calendar: calendar)
        XCTAssertEqual(month.leadingBlanks, 6)
        XCTAssertEqual(month.count, 30)
        XCTAssertEqual(month.shifted(1).leadingBlanks, 1)
    }

    func testScaleAndMissingData() {
        let half: Int64 = 512 * 1024 * 1024
        XCTAssertEqual([0, 1, half - 1, half, 2 * half, 4 * half, 8 * half, 100 * half].map(UsageMonth.level),
                       [0, 1, 1, 2, 3, 4, 5, 5])
        XCTAssertEqual(UsageMonth.total([]), "—")
    }
}
