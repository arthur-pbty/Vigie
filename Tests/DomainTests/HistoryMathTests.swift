import XCTest

@testable import VigieCore

final class HistoryMathTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_796_327_052)

    private func beat(_ status: HeartbeatStatus, _ minutes: Double, ping: Double? = nil) -> Heartbeat {
        Heartbeat(monitorID: 1, status: status, time: base.addingTimeInterval(minutes * 60), ping: ping)
    }

    // MARK: - Barre de battements

    func testHeartbeatBarPadsOnTheLeftWhenHistoryIsShort() {
        let slots = HeartbeatBar.slots(from: [beat(.up, 1), beat(.down, 2), beat(.pending, 3)], count: 5)

        XCTAssertEqual(slots, [nil, nil, .up, .down, .pending])
    }

    func testHeartbeatBarKeepsTheMostRecentBeats() {
        let beats = (0..<10).map { beat($0 == 9 ? .down : .up, Double($0)) }

        XCTAssertEqual(HeartbeatBar.slots(from: beats, count: 3), [.up, .up, .down])
        XCTAssertEqual(HeartbeatBar.slots(from: beats, count: 0), [])
    }

    // MARK: - Temps de réponse

    func testPingStatisticsIgnoreBeatsWithoutPing() throws {
        let statistics = try XCTUnwrap(
            PingStatistics(beats: [beat(.up, 1, ping: 100), beat(.down, 2), beat(.up, 3, ping: 300), beat(.up, 4, ping: 200)])
        )

        XCTAssertEqual(statistics.minimum, 100)
        XCTAssertEqual(statistics.maximum, 300)
        XCTAssertEqual(statistics.average, 200)
        XCTAssertNil(PingStatistics(beats: [beat(.down, 1)]))
    }

    func testPingSeriesKeepsEveryPointWhenFewEnough() {
        let points = PingSeries.points(from: [beat(.up, 1, ping: 10), beat(.down, 2), beat(.up, 3, ping: 30)], maximumPoints: 10)

        XCTAssertEqual(points.map(\.ping), [10, 30])
        XCTAssertEqual(points.map(\.date), [base.addingTimeInterval(60), base.addingTimeInterval(180)])
    }

    func testPingSeriesAveragesBucketsWhenTooManyPoints() {
        let beats = (1...10).map { beat(.up, Double($0), ping: Double($0)) }

        let points = PingSeries.points(from: beats, maximumPoints: 5)

        XCTAssertEqual(points.map(\.ping), [1.5, 3.5, 5.5, 7.5, 9.5])
        XCTAssertEqual(points.first?.date, base.addingTimeInterval(60))
    }

    func testPingSeriesFromAggregatedChartSkipsEmptyBuckets() {
        let chart = [
            ChartPoint(date: base, up: 60, down: 0, averagePing: 120),
            ChartPoint(date: base.addingTimeInterval(3600), up: 0, down: 0, averagePing: 0),
            ChartPoint(date: base.addingTimeInterval(7200), up: 10, down: 50, averagePing: nil)
        ]

        XCTAssertEqual(PingSeries.points(from: chart).map(\.ping), [120])
    }

    // MARK: - Pannes

    func testDowntimeSpansCoverConsecutiveDownBeats() {
        let spans = DowntimeSpans.spans(in: [beat(.up, 0), beat(.down, 1), beat(.down, 2), beat(.up, 3), beat(.down, 4)])

        XCTAssertEqual(
            spans,
            [
                DateInterval(start: base.addingTimeInterval(60), end: base.addingTimeInterval(180)),
                DateInterval(start: base.addingTimeInterval(240), end: base.addingTimeInterval(240))
            ]
        )
    }

    func testDowntimeOfAggregatedChart() {
        let chart = [
            ChartPoint(date: base, up: 60, down: 0, averagePing: 120),
            ChartPoint(date: base.addingTimeInterval(3600), up: 50, down: 10, averagePing: 100)
        ]

        XCTAssertEqual(DowntimeSpans.spans(in: chart, bucket: 3600), [DateInterval(start: base.addingTimeInterval(3600), duration: 3600)])
    }

    // MARK: - Reconnexion

    func testReconnectDelayGrowsThenCaps() {
        XCTAssertEqual((0..<7).map(ReconnectPolicy.delay(attempt:)), [1, 2, 5, 10, 30, 30, 30])
        XCTAssertEqual(ReconnectPolicy.delay(attempt: -1), 1)
    }

    // MARK: - Événements par jour

    func testEventsAreGroupedByLocalDayKeepingOrder() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
        // 19:44 UTC le 3 = 20:44 à Paris ; 23:30 UTC le 2 = 00:30 le 3 à Paris ; 22:00 UTC le 2 = 23:00 le 2.
        let events = [
            Heartbeat(monitorID: 1, status: .up, time: base, isImportant: true),
            Heartbeat(monitorID: 2, status: .down, time: base.addingTimeInterval(-(20 * 3600 + 14 * 60)), isImportant: true),
            Heartbeat(monitorID: 1, status: .down, time: base.addingTimeInterval(-(21 * 3600 + 44 * 60)), isImportant: true)
        ]

        let days = EventDay.group(events, calendar: calendar)

        XCTAssertEqual(days.count, 2)
        XCTAssertEqual(days[0].events.map(\.monitorID), [1, 2])
        XCTAssertEqual(days[1].events.map(\.monitorID), [1])
        XCTAssertEqual(days[0].day, calendar.startOfDay(for: base))
    }
}
