import DeckCore
import XCTest

final class WindowListLayoutTests: XCTestCase {
    func testStripStaysPutAndListFollowsTileOnOffsetDisplays() {
        for width: CGFloat in [640, 1451, 2560] {
            let screen = CGRect(x: -width, y: 80, width: width, height: 900)
            for apps in [1, 3, 30] {
                let strip = StripLayout(count: apps, screenWidth: width, searching: false)
                for index in 0..<apps {
                    let range = strip.visible(count: apps, selected: index)
                    let list = WindowListLayout(strip: strip, screen: screen, visible: range,
                                                selected: index, count: 20)
                    XCTAssertTrue(screen.contains(list.panelFrame))
                    XCTAssertEqual(list.panelFrame.minX + list.stripOrigin.x, floor(screen.midX - strip.size.width / 2))
                    XCTAssertEqual(list.panelFrame.minY + list.stripOrigin.y, floor(screen.midY - strip.size.height / 2))
                    let offset = CGFloat(index - range.lowerBound) - CGFloat(range.count - 1) / 2
                    let x = list.stripOrigin.x + strip.size.width / 2 + offset * (strip.tile + strip.gap)
                    XCTAssertTrue((list.listFrame.minX...list.listFrame.maxX).contains(x))
                    if apps <= 3 {
                        XCTAssertEqual(list.listFrame.midX, x, accuracy: 0.5)
                    }
                    XCTAssertGreaterThan(list.stripOrigin.y, list.listFrame.maxY)
                }
            }
        }
    }

    func testPagedRowsHitFromTopToBottomAndIgnoreGaps() {
        let screen = CGRect(x: 150, y: -340, width: 600, height: 340)
        let strip = StripLayout(count: 4, screenWidth: screen.width, searching: false)
        let list = WindowListLayout(strip: strip, screen: screen, visible: 0..<4, selected: 3, count: 30)
        XCTAssertTrue(screen.contains(list.panelFrame))
        XCTAssertLessThan(list.slots, 7)
        for anchor in 0..<30 {
            let visible = list.visible(count: 30, anchor: anchor)
            XCTAssertTrue(visible.contains(anchor))
            for (offset, row) in visible.enumerated() {
                let y = list.listFrame.maxY - WindowListLayout.inset - (CGFloat(offset) + 0.5) * WindowListLayout.rowHeight
                XCTAssertEqual(list.hitTest(CGPoint(x: list.listFrame.midX, y: y), visible: visible), row)
                XCTAssertNil(list.hitTest(CGPoint(x: list.listFrame.minX, y: y), visible: visible))
            }
            XCTAssertNil(list.hitTest(CGPoint(x: list.listFrame.midX, y: 1), visible: visible))
            XCTAssertNil(list.hitTest(list.stripOrigin, visible: visible))
        }
    }
}
