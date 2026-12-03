import XCTest

@testable import VigieCore

final class VigieLinkTests: XCTestCase {
    func testLinksRoundTrip() {
        for link in [VigieLink.monitors, .events, .monitor(12)] {
            XCTAssertEqual(VigieLink(url: link.url), link)
        }
        XCTAssertEqual(VigieLink.monitor(12).url.absoluteString, "vigie://monitor/12")
    }

    func testForeignOrMalformedLinksAreIgnored() throws {
        XCTAssertNil(VigieLink(url: try XCTUnwrap(URL(string: "https://monitor/12"))))
        XCTAssertNil(VigieLink(url: try XCTUnwrap(URL(string: "vigie://monitor/abc"))))
        XCTAssertNil(VigieLink(url: try XCTUnwrap(URL(string: "vigie://monitor"))))
        XCTAssertNil(VigieLink(url: try XCTUnwrap(URL(string: "vigie://inconnu"))))
    }
}
