#if canImport(FoundationNetworking)
    import XCTest

    @testable import VigieCore

    /// Le recollage ne sert que sous Linux, où Foundation livre parfois un
    /// long message WebSocket en plusieurs morceaux.
    final class WebSocketFragmentJoinerTests: XCTestCase {
        func testCompleteMessagesPassThrough() {
            var joiner = WebSocketFragmentJoiner()

            XCTAssertEqual(joiner.append("2"), "2")
            XCTAssertEqual(joiner.append(#"42["avgPing",1,8.5]"#), #"42["avgPing",1,8.5]"#)
            XCTAssertEqual(joiner.append("40"), "40")
        }

        func testSplitMessageIsJoined() {
            var joiner = WebSocketFragmentJoiner()

            XCTAssertNil(joiner.append(#"42["monitorList",{"1":{"name":"A","#))
            XCTAssertNil(joiner.append(#""tags":[]},"2":{"#))
            XCTAssertEqual(
                joiner.append(#""name":"B"}}]"#),
                #"42["monitorList",{"1":{"name":"A","tags":[]},"2":{"name":"B"}}]"#
            )
            XCTAssertEqual(joiner.append("3"), "3")
        }

        func testBracketsInsideStringsAreIgnored() {
            var joiner = WebSocketFragmentJoiner()

            XCTAssertNil(joiner.append(#"42["heartbeat",{"msg":"refus ] et } \" ["#))
            XCTAssertEqual(joiner.append(#"" }]"#), #"42["heartbeat",{"msg":"refus ] et } \" [" }]"#)
        }
    }
#endif
