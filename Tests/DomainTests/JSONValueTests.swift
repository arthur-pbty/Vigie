import XCTest

@testable import VigieCore

final class JSONValueTests: XCTestCase {
    // MARK: - Lecture

    func testParsesNestedDocument() throws {
        let value = try JSONValue.parse(#" {"a": 1, "b": [true, false, null], "c": {"d": "x"}, "e": -2.5e2} "#)

        XCTAssertEqual(
            value,
            .object([
                "a": .number(1),
                "b": .array([.bool(true), .bool(false), .null]),
                "c": .object(["d": .string("x")]),
                "e": .number(-250)
            ])
        )
    }

    func testParsesStringEscapesAndSurrogatePairs() throws {
        let value = try JSONValue.parse(#"["café \"ok\" \\ \/ \n", "😀", "été"]"#)

        XCTAssertEqual(value, .array([.string("café \"ok\" \\ / \n"), .string("😀"), .string("été")]))
    }

    func testRejectsMalformedDocuments() {
        for text in [#"{"a":}"#, "[1,]", "tru", #""unterminated"#, #"{"a":1} x"#, "", "[1 2]", #"{"a" 1}"#] {
            XCTAssertThrowsError(try JSONValue.parse(text), "accepté à tort : \(text)")
        }
    }

    // MARK: - Écriture

    func testEncodesCompactJSONWithSortedKeys() {
        let value = JSONValue.object([
            "username": .string("arthur"),
            "password": .string("p\"é\\"),
            "token": .string("")
        ])

        XCTAssertEqual(value.jsonString, #"{"password":"p\"é\\","token":"","username":"arthur"}"#)
    }

    func testEncodesIntegralNumbersWithoutFraction() {
        XCTAssertEqual(JSONValue.array([.number(15), .number(2.5), .number(-0.25), .number(-3)]).jsonString, "[15,2.5,-0.25,-3]")
    }

    func testEscapesControlCharacters() {
        XCTAssertEqual(JSONValue.string("a\nb\u{01}").jsonString, #""a\nb\u0001""#)
    }

    func testEncodedTextParsesBackToSameValue() throws {
        let value = JSONValue.object([
            "list": .array([.null, .bool(true), .number(0.5)]),
            "text": .string("ligne 1\nligne \"2\" 😀")
        ])

        XCTAssertEqual(try JSONValue.parse(value.jsonString), value)
    }

    // MARK: - Accès typés

    func testIntValueAcceptsWholeNumbersAndNumericStrings() {
        XCTAssertEqual(JSONValue.number(12).intValue, 12)
        XCTAssertEqual(JSONValue.string("12").intValue, 12)
        XCTAssertNil(JSONValue.number(12.5).intValue)
        XCTAssertNil(JSONValue.string("douze").intValue)
        XCTAssertNil(JSONValue.null.intValue)
    }

    func testBoolValueAcceptsSQLiteIntegersAndStrings() {
        XCTAssertEqual(JSONValue.bool(true).boolValue, true)
        XCTAssertEqual(JSONValue.number(1).boolValue, true)
        XCTAssertEqual(JSONValue.number(0).boolValue, false)
        XCTAssertEqual(JSONValue.string("true").boolValue, true)
        XCTAssertEqual(JSONValue.string("0").boolValue, false)
        XCTAssertNil(JSONValue.string("peut-être").boolValue)
    }

    func testDoubleValueAcceptsNumericStrings() {
        XCTAssertEqual(JSONValue.number(0.25).doubleValue, 0.25)
        XCTAssertEqual(JSONValue.string("42.5").doubleValue, 42.5)
        XCTAssertNil(JSONValue.string("").doubleValue)
        XCTAssertNil(JSONValue.bool(true).doubleValue)
    }

    func testSubscriptsReadObjectsAndArrays() throws {
        let value = try JSONValue.parse(#"{"list":[{"id":3}]}"#)

        XCTAssertEqual(value["list"]?[0]?["id"]?.intValue, 3)
        XCTAssertNil(value["absent"])
        XCTAssertNil(value["list"]?[4])
    }
}
