import XCTest

@testable import VigieCore

final class LoginReplyTests: XCTestCase {
    private func reply(_ json: String, _ step: LoginStep = .password) throws -> LoginReply {
        LoginReply(arguments: [try JSONValue.parse(json)], step: step)
    }

    func testSuccessKeepsTheSessionToken() throws {
        XCTAssertEqual(try reply(#"{"ok":true,"token":"eyJ.jwt"}"#), .success(token: "eyJ.jwt"))
        XCTAssertEqual(try reply(#"{"ok":true}"#, .token), .success(token: nil))
    }

    func testTwoFactorCodeRequested() throws {
        XCTAssertEqual(try reply(#"{"tokenRequired":true}"#), .twoFactorRequired)
    }

    func testIncorrectCredentialsInBothVersions() throws {
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"authIncorrectCreds","msgi18n":true}"#), .failure(.incorrectCredentials))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"Incorrect username or password."}"#), .failure(.incorrectCredentials))
    }

    func testInvalidTokenMeansWrongCodeAtLoginButExpiredSessionLater() throws {
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"authInvalidToken","msgi18n":true}"#), .failure(.invalidTwoFactorCode))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"Invalid Token!"}"#), .failure(.invalidTwoFactorCode))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"authInvalidToken","msgi18n":true}"#, .token), .failure(.sessionExpired))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"Invalid token."}"#, .token), .failure(.sessionExpired))
    }

    func testDisabledAccountAndRateLimit() throws {
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"authUserInactiveOrDeleted","msgi18n":true}"#), .failure(.accountDisabled))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"The user is inactive or deleted."}"#, .token), .failure(.accountDisabled))
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"Too frequently, try again later."}"#), .failure(.rateLimited))
    }

    func testUnknownMessagesAreKeptAndUnreadableRepliesFlagged() throws {
        XCTAssertEqual(try reply(#"{"ok":false,"msg":"Database locked"}"#), .failure(.server("Database locked")))
        XCTAssertEqual(LoginReply(arguments: [], step: .password), .failure(.unexpectedResponse))
        XCTAssertEqual(try reply(#"{"ok":false}"#), .failure(.unexpectedResponse))
    }

    func testActionReply() throws {
        XCTAssertNil(ActionReply.failureMessage(in: [try JSONValue.parse(#"{"ok":true,"msg":"successPaused","msgi18n":true}"#)]))
        XCTAssertEqual(
            ActionReply.failureMessage(in: [try JSONValue.parse(#"{"ok":false,"msg":"You are not logged in."}"#)]),
            "You are not logged in."
        )
        XCTAssertNotNil(ActionReply.failureMessage(in: []))
    }
}
