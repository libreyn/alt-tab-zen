import XCTest
import DeckCore

final class StripTests: XCTestCase {
    func testSelectionAlwaysFits() {
        for width in [640, 1024, 1512, 2560] {
            for count in [0, 1, 2, 8, 14, 50] {
                let strip = StripLayout(count: count, screenWidth: CGFloat(width))
                XCTAssertLessThanOrEqual(strip.size.width, CGFloat(width) * 0.9)
                XCTAssertTrue((72...112).contains(strip.tile))
                for index in 0..<count {
                    let visible = strip.visible(count: count, selected: index)
                    XCTAssertTrue(visible.contains(index))
                    XCTAssertEqual(visible.count, strip.slots)
                }
                XCTAssertEqual(strip.visible(count: 0, selected: 0), 0..<0)
            }
        }
    }

    func testSearchHeaderIsReservedAndNeverSelectsAnIcon() {
        for size in [IconSize.automatic, IconSize(points: 64), IconSize(points: 144)] {
            for count in [0, 1, 8, 50] {
                let strip = StripLayout(count: count, screenWidth: 1024, iconSize: size)
                let bodyHeight = strip.tile + strip.topInset + strip.captionHeight
                XCTAssertEqual(strip.size.height, bodyHeight + StripLayout.searchHeader)
                XCTAssertGreaterThanOrEqual(strip.size.width, 360)
                let header = CGPoint(x: strip.size.width / 2, y: bodyHeight + 1)
                let icons = strip.visible(count: count, selected: 0)
                XCTAssertNil(strip.hitTest(header, visible: icons))
                XCTAssertNil(strip.searchHit(header, visible: strip.searchRange(count: count, anchor: 0)))
            }
        }
    }

    func testCompactStripAndSliderBounds() {
        XCTAssertEqual(IconSize(stored: "invalid"), .automatic)
        XCTAssertEqual(IconSize(stored: "automatic"), .automatic)
        XCTAssertEqual(IconSize(stored: "-1").points, 64)
        XCTAssertEqual(IconSize(stored: "500").points, 144)
        for value in IconSize.range {
            let size = IconSize(stored: String(value))
            let compact = StripLayout(count: 1, screenWidth: 1280, showsSearchBar: false, iconSize: size)
            let full = StripLayout(count: 1, screenWidth: 1280, iconSize: size)
            XCTAssertFalse(compact.showsSearchBar)
            XCTAssertEqual(compact.tile, CGFloat(value))
            XCTAssertEqual(full.tile, compact.tile)
            XCTAssertEqual(compact.size.height + StripLayout.searchHeader, full.size.height)
            XCTAssertLessThan(compact.size.width, full.size.width)
        }
    }

    func testSearchKeepsRoomForTyping() {
        let strip = StripLayout(count: 1, screenWidth: 1024)
        XCTAssertGreaterThanOrEqual(strip.size.width, 360)
        XCTAssertEqual(strip.visible(count: 1, selected: 0), 0..<1)
    }

    func testHitTestingPagedStripAndGaps() {
        let strip = StripLayout(count: 40, screenWidth: 1024)
        let range = strip.visible(count: 40, selected: 25)
        let y = strip.captionHeight + 10
        XCTAssertGreaterThan(range.lowerBound, 0)
        for (offset, index) in range.enumerated() {
            let x = 18 + CGFloat(offset) * (strip.tile + strip.gap)
            XCTAssertEqual(strip.hitTest(CGPoint(x: x + 10, y: y), visible: range), index)
            XCTAssertNil(strip.hitTest(CGPoint(x: x + strip.tile + 1, y: y), visible: range))
        }
    }

    func testSearchHitTestingAndEmptyState() {
        let strip = StripLayout(count: 6, screenWidth: 1512)
        let center = strip.size.width / 2
        XCTAssertEqual(strip.hitTest(CGPoint(x: center, y: 90), visible: 0..<1), 0)
        for point in [CGPoint(x: 40, y: 90), CGPoint(x: center, y: 20), CGPoint(x: center, y: 190)] {
            XCTAssertNil(strip.hitTest(point, visible: 0..<1))
        }
        XCTAssertNil(strip.hitTest(CGPoint(x: center, y: 90), visible: 0..<0))
    }
}
