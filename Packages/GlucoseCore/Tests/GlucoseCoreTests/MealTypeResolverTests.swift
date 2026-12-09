import XCTest
@testable import GlucoseCore

final class MealTypeResolverTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    func at(_ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: h, minute: m))!
    }

    func testDefaultWindows() {
        let r = MealTypeResolver()
        XCTAssertEqual(r.resolve(at(7), calendar: cal), .breakfast)
        XCTAssertEqual(r.resolve(at(12), calendar: cal), .lunch)
        XCTAssertEqual(r.resolve(at(18), calendar: cal), .dinner)
        XCTAssertEqual(r.resolve(at(23), calendar: cal), .other)
        XCTAssertEqual(r.resolve(at(3), calendar: cal), .other)
    }

    func testBoundaries() {
        let r = MealTypeResolver()
        XCTAssertEqual(r.resolve(at(9, 59), calendar: cal), .breakfast)
        XCTAssertEqual(r.resolve(at(10, 0), calendar: cal), .lunch)
        XCTAssertEqual(r.resolve(at(14, 59), calendar: cal), .lunch)
        XCTAssertEqual(r.resolve(at(15, 0), calendar: cal), .other)
        XCTAssertEqual(r.resolve(at(16, 0), calendar: cal), .dinner)
        XCTAssertEqual(r.resolve(at(21, 0), calendar: cal), .other)
    }

    func testCustomWindows() {
        let r = MealTypeResolver(windows: MealTimeWindows(breakfast: 6..<9, lunch: 11..<14, dinner: 18..<22))
        XCTAssertEqual(r.resolve(at(9, 30), calendar: cal), .other)
        XCTAssertEqual(r.resolve(at(11, 0), calendar: cal), .lunch)
        XCTAssertEqual(r.resolve(at(21, 30), calendar: cal), .dinner)
    }
}
