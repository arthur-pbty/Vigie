import XCTest

@testable import VigieCore

final class SnapshotThrottleTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_796_327_052)

    private func snapshot(after seconds: TimeInterval, down: Int = 0, ping: Double = 40) -> StatusSnapshot {
        StatusSnapshot(
            generatedAt: start.addingTimeInterval(seconds),
            serverName: "kuma.example.com",
            counts: StatusCounts(up: 3 - down, down: down),
            entries: [StatusSnapshot.Entry(id: 1, name: "API", state: down > 0 ? .down : .up, ping: ping)]
        )
    }

    func testFirstSnapshotIsPublished() {
        var throttle = SnapshotThrottle()

        XCTAssertTrue(throttle.shouldPublish(snapshot(after: 0)))
    }

    func testMeasurementsAloneWaitForTheInterval() {
        var throttle = SnapshotThrottle()
        _ = throttle.shouldPublish(snapshot(after: 0))

        XCTAssertFalse(throttle.shouldPublish(snapshot(after: 30, ping: 90)))
        XCTAssertFalse(throttle.shouldPublish(snapshot(after: 119, ping: 70)))
        XCTAssertTrue(throttle.shouldPublish(snapshot(after: 121, ping: 70)))
        XCTAssertFalse(throttle.shouldPublish(snapshot(after: 150, ping: 75)))
    }

    func testStateChangeIsPublishedAtOnce() {
        var throttle = SnapshotThrottle()
        _ = throttle.shouldPublish(snapshot(after: 0))

        XCTAssertTrue(throttle.shouldPublish(snapshot(after: 5, down: 1)))
        XCTAssertTrue(throttle.shouldPublish(snapshot(after: 9, down: 0)))
    }

    func testResetPublishesTheNextSnapshot() {
        var throttle = SnapshotThrottle()
        _ = throttle.shouldPublish(snapshot(after: 0))

        throttle.reset()

        XCTAssertTrue(throttle.shouldPublish(snapshot(after: 1)))
    }
}
