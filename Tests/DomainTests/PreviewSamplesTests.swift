#if DEBUG
    import XCTest

    @testable import VigieCore

    /// Les aperçus SwiftUI reposent sur ces données : elles doivent couvrir
    /// chaque état et rester cohérentes.
    @MainActor
    final class PreviewSamplesTests: XCTestCase {
        func testSampleDashboardShowsEveryKindOfState() {
            let dashboard = PreviewSamples.dashboard()

            XCTAssertTrue(dashboard.isInitialSyncComplete)
            XCTAssertEqual(dashboard.counts, StatusCounts(up: 4, down: 1, pending: 1, paused: 1))
            XCTAssertEqual(dashboard.monitors(matching: .all, search: "").first?.name, "Base de données")
            XCTAssertNotNil(dashboard.certificate(of: PreviewSamples.Monitors.api))
            XCTAssertFalse(dashboard.recentEvents(limit: 20).isEmpty)
            XCTAssertEqual(dashboard.children(of: PreviewSamples.Monitors.home).map(\.name), ["Domotique"])
        }

        func testPreviewSessionIsSignedInAndLive() {
            let session = SessionStore.preview()

            XCTAssertEqual(session.phase, .live)
            XCTAssertTrue(session.isSynchronized)
            XCTAssertEqual(session.serverName, "kuma.exemple.fr")
            XCTAssertNil(SessionStore.preview(signedIn: false).account)
        }
    }
#endif
