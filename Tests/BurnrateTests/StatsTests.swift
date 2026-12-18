import Foundation
import Testing
@testable import BurnrateCore

@Suite("Stats aggregation")
struct StatsTests {
    let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    @Test func mergeSumsSameHour() {
        let h = at("2026-12-18T10:00:00Z")
        let merged = [TokenBucket(start: h, input: 1, output: 2), TokenBucket(start: h, input: 3, output: 4, cacheRead: 5)].merged()
        #expect(merged == [TokenBucket(start: h, input: 4, output: 6, cacheRead: 5)])
    }

    @Test func lastHoursZeroFillsAndDropsOld() {
        let buckets = [TokenBucket(start: at("2026-12-18T09:00:00Z"), input: 10, output: 5),
                       TokenBucket(start: at("2026-12-17T01:00:00Z"), input: 99)]  // older than 3 hours: dropped
        let series = buckets.lastHours(3, now: at("2026-12-18T10:42:00Z"), calendar: utc)
        #expect(series.map(\.start) == [at("2026-12-18T08:00:00Z"), at("2026-12-18T09:00:00Z"), at("2026-12-18T10:00:00Z")])
        #expect(series.map(\.total) == [0, 15, 0])
    }

    @Test func lastDaysSumsHoursIntoDays() {
        let buckets = [TokenBucket(start: at("2026-12-18T01:00:00Z"), input: 1),
                       TokenBucket(start: at("2026-12-18T23:00:00Z"), output: 2),
                       TokenBucket(start: at("2026-12-16T12:00:00Z"), input: 7)]
        let series = buckets.lastDays(3, now: at("2026-12-18T23:30:00Z"), calendar: utc)
        #expect(series.map(\.total) == [7, 0, 3])
        #expect(series.last?.start == at("2026-12-18T00:00:00Z"))
    }
}
