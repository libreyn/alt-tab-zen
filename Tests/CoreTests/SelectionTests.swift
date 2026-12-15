import XCTest
import DeckCore

final class SelectionTests: XCTestCase {
    func testWrap() {
        XCTAssertEqual(Selection.move(0, by: -1, count: 7), 6)
        XCTAssertEqual(Selection.move(6, by: 1, count: 7), 0)
        XCTAssertEqual(Selection.move(0, by: 1, count: 0), 0)
    }
    func testStart() {
        XCTAssertEqual(Selection.start(active: nil, backwards: false, count: 3), 0)
        XCTAssertEqual(Selection.start(active: 0, backwards: false, count: 3), 1)
        XCTAssertEqual(Selection.start(active: 0, backwards: true, count: 3), 2)
        XCTAssertEqual(Selection.start(active: 0, backwards: true, count: 1), 0)
    }
    func testQuery() {
        XCTAssertTrue(Selection.matches("Notes Weekly Meeting", query: "meeting  not"))
        XCTAssertFalse(Selection.matches("Notes Weekly Meeting", query: "notes tomorrow"))
        XCTAssertTrue(Selection.matches("Browser", query: ""))
    }

    func testSearchAcrossScripts() {
        // Exercise both endpoints of the Hangul syllable range in user input.
        for scalar in [Unicode.Scalar(0xAC00)!, Unicode.Scalar(0xD7A3)!] {
            let token = String(scalar)
            let title = "Notes Weekly " + token
            XCTAssertTrue(Selection.matches(title, query: token + "  not"))
            XCTAssertFalse(Selection.matches(title, query: token + " missing"))
        }
    }
}
