import CoreGraphics
import XCTest
import DeckCore

private struct Item: SwitchTarget {
    let appID: String
    var name: String { appID }
    var title = ""
    var minimized = false
    var hasWindow = true
    var hidden = false
    var fullscreen = false
    var bounds: CGRect?
    var onVisibleSpace = true
}

final class FilterTests: XCTestCase {
    private let rows = [
        Item(appID: "A", title: "first", minimized: true),
        Item(appID: "B", hasWindow: false),
        Item(appID: "A", title: "second"),
        Item(appID: "C", title: "third", hidden: true),
        Item(appID: "A", title: "fourth"),
        Item(appID: "D", minimized: true)
    ]

    func testFilterBeforeGrouping() {
        let f = Filters()
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.title), ["second", "third"])
        XCTAssertEqual(f.results(rows, query: "four", trusted: true).map(\.title), ["fourth"])
        XCTAssertTrue(f.results(rows, query: "first", trusted: true).isEmpty)
    }

    func testIndependentToggles() {
        var f = Filters()
        f.hideHidden = true
        f.hideWindowless = false
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.appID), ["B", "A"])
        f.hideMinimized = false
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.appID), ["A", "B", "D"])
        f.groupApps = false
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.appID), ["A", "B", "A", "A", "D"])
    }

    func testExclusionsAlsoApplyToSearchAndFallback() {
        var f = Filters()
        f.excluded["A"] = "App A"
        XCTAssertTrue(f.results(rows, query: "four", trusted: true).isEmpty)
        XCTAssertEqual(f.results(rows, query: "", trusted: false).map(\.appID), ["B", "C"])
        f.excluded.removeAll()
        XCTAssertEqual(f.results(rows, query: "", trusted: true).first?.appID, "A")
    }
    func testDeferredWindowsDoNotRepresentAppsWithNormalWindows() {
        var f = Filters()
        f.hideMinimized = false
        f.minimizedLast = true
        f.hiddenLast = true
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.title), ["second", "third", ""])
        f.groupApps = false
        XCTAssertEqual(f.results(rows, query: "", trusted: true).map(\.title), ["second", "fourth", "first", "third", ""])
    }

    func testRulesAndPersistence() throws {
        var f = Filters()
        f.hideWindowless = false
        var rule = AppRule(name: "A")
        rule.skipWindowless = true
        rule.skipFullscreen = true
        rule.titleContains = "SecOND"
        rule.pauseFullscreen = true
        XCTAssertFalse(rule.pauses(fullscreen: false))
        XCTAssertTrue(rule.pauses(fullscreen: true))
        rule.pauseShortcuts = true
        XCTAssertTrue(rule.pauses(fullscreen: false))
        f.rules["A"] = try JSONDecoder().decode(AppRule.self, from: JSONEncoder().encode(rule))
        XCTAssertEqual(f.rules["A"], rule)
        let extra = [Item(appID: "A", fullscreen: true), Item(appID: "A", hasWindow: false)]
        XCTAssertEqual(f.results(extra + rows, query: "", trusted: true).map(\.title), ["", "third", "fourth"])
        XCTAssertTrue(f.results(rows, query: "second", trusted: true).isEmpty)
        f.rules.removeAll()
        XCTAssertEqual(f.results(rows, query: "second", trusted: true).count, 1)
    }

    func testLocationAndFallback() {
        var f = Filters()
        let left = CGRect(x: -200, y: 0, width: 200, height: 200)
        let items = [Item(appID: "A", fullscreen: true, bounds: left),
                     Item(appID: "B", bounds: left, onVisibleSpace: false),
                     Item(appID: "C", bounds: left.offsetBy(dx: 200, dy: 0)),
                     Item(appID: "D", bounds: left)]
        f.screen = left
        f.visibleSpacesOnly = true
        XCTAssertEqual(f.results(items, query: "", trusted: true).map(\.appID), ["A", "D"])
        f.hideFullscreen = true
        XCTAssertEqual(f.results(items, query: "", trusted: true).map(\.appID), ["D"])
        XCTAssertEqual(f.results(items, query: "", trusted: false).count, 4)
    }

    func testIconSizesAndHover() {
        for (stored, target) in zip(["automatic", "small", "medium", "large", "89"], [78, 72, 96, 128, 89]) {
            let size = IconSize(stored: stored)
            let layout = StripLayout(count: 30, screenWidth: 1040, iconSize: size)
            XCTAssertEqual(layout.tile, CGFloat(target))
            XCTAssertLessThanOrEqual(layout.size.width, 936)
            let range = layout.visible(count: 30, selected: 29)
            XCTAssertEqual(layout.hitTest(CGPoint(x: layout.size.width - 24, y: 60), visible: range), 29)
        }
    }
}

extension FilterTests {
    func testPermissionLossDoesNotExposeCachedTitlesInSearch() {
        let cached = [Item(appID: "Browser", title: "private window")]
        XCTAssertTrue(Filters().results(cached, query: "private", trusted: false).isEmpty)
        XCTAssertEqual(Filters().results(cached, query: "Browser", trusted: false).count, 1)
    }

}

extension FilterTests {
    func testScanInvalidatedInBothPermissionDirections() {
        let trusted = ScanContext(trusted:true, locate:true, visibleOnly:true)
        let fallback = ScanContext(trusted:false, locate:true, visibleOnly:true)
        XCTAssertFalse(trusted.supports(fallback))
        XCTAssertFalse(fallback.supports(trusted))
        XCTAssertTrue(fallback.supports(ScanContext(trusted:false, locate:false, visibleOnly:false)))
    }

    func testScanRequiresFreshLocationMetadata() {
        let basic = ScanContext(trusted:true, locate:false, visibleOnly:false)
        let screen = ScanContext(trusted:true, locate:true, visibleOnly:false)
        let spaces = ScanContext(trusted:true, locate:false, visibleOnly:true)
        XCTAssertFalse(basic.supports(screen))
        XCTAssertFalse(screen.supports(spaces))
        XCTAssertTrue(spaces.supports(screen))
        XCTAssertTrue(screen.supports(basic))
    }

    func testQueriesAcrossGroupedExcludedAndHiddenWindows() {
        let items = [Item(appID:"Docs", title:"Meeting 1", minimized:true),
                     Item(appID:"Docs", title:"Meeting 2"),
                     Item(appID:"Chat", title:"Meeting 3", hidden:true)]
        for grouped in [true,false] {
            for minimized in [true,false] {
                for hidden in [true,false] {
                    var f = Filters()
                    f.groupApps = grouped
                    f.hideMinimized = minimized
                    f.hideHidden = hidden
                    let actual = f.results(items,query:"Meeting",trusted:true)
                    XCTAssertEqual(actual.count, (minimized ? 1 : 2) + (hidden ? 0 : 1))
                    f.excluded["Docs"] = "Docs"
                    XCTAssertTrue(f.results(items,query:"docs",trusted:true).isEmpty)
                }
            }
        }
    }
}

extension FilterTests {
    func testMinimizedDuringSelectionUsesAnotherWindowOfSameApp() {
        let picked = Item(appID:"A", title:"Draft")
        let other = Item(appID:"A", title:"Notes")
        let result = Filters().focusTarget(picked, siblings:[Item(appID:"B"), other],
                                           query:"", trusted:true) { item in
            var live = item
            live.minimized = item.title == "Draft"
            return live
        }
        XCTAssertEqual(result?.title, "Notes")
    }

    func testNoEligibleSiblingCancelsInsteadOfRestoring() {
        let picked = Item(appID:"A", title:"Draft")
        XCTAssertNil(Filters().focusTarget(picked, siblings:[Item(appID:"B")],
                                            query:"", trusted:true) { _ in Item(appID:"A", minimized:true) })
        XCTAssertNil(Filters().focusTarget(picked, siblings:[Item(appID:"A", hasWindow:false)],
                                            query:"", trusted:true) { $0.hasWindow ? nil : $0 })
    }

    func testExplicitWindowChoiceNeverRedirects() {
        var filters = Filters()
        filters.groupApps = false
        let picked = Item(appID:"A", title:"Draft")
        XCTAssertNil(filters.focusTarget(picked, siblings:[Item(appID:"A", title:"Other")],
                                         query:"", trusted:true) { $0.title == "Draft" ? nil : $0 })
    }

    func testSearchSelectionDoesNotRedirectToAnotherMatchingDocument() {
        var filters = Filters()
        var rule = AppRule(name:"A")
        rule.titleContains = "skip"
        filters.rules["A"] = rule
        let picked = Item(appID:"A", title:"Doc 1")
        let siblings = ["Unrelated","Skip doc 2","Doc 3"].map { Item(appID:"A",title:$0) }
        let next = filters.focusTarget(picked, siblings:siblings, query:"doc",trusted:true) {
            $0.title == picked.title ? nil : $0
        }
        XCTAssertNil(next)
        let fallback = filters.focusTarget(picked, siblings: Array(siblings.dropFirst()), query: "", trusted: true) {
            $0.title == picked.title ? nil : $0
        }
        XCTAssertEqual(fallback?.title, "Doc 3")
    }

    func testMinimizedPolicyIsPreservedAtCommit() {
        var filters = Filters()
        filters.hideMinimized = false
        let picked = Item(appID:"A", title:"Draft", minimized:true)
        let other = Item(appID:"A", title:"Other")
        XCTAssertEqual(filters.focusTarget(picked,siblings:[other],query:"",trusted:true){$0}?.title,"Draft")
        filters.minimizedLast = true
        XCTAssertEqual(filters.focusTarget(picked,siblings:[other],query:"",trusted:true){$0}?.title,"Other")
        XCTAssertEqual(filters.focusTarget(picked,siblings:[],query:"",trusted:true){$0}?.title,"Draft")
    }

    func testPermissionLossDoesNotReuseWindowOrReadItsTitle() {
        let picked = Item(appID:"A",title:"Window")
        XCTAssertNil(Filters().focusTarget(picked,siblings:[],query:"",trusted:false) { item in
            XCTFail("No AX reads after permission loss")
            return item
        })
        let basic = Item(appID:"A",hasWindow:false)
        XCTAssertNotNil(Filters().focusTarget(basic,siblings:[],query:"",trusted:false) { $0 })
    }
}

extension FilterTests {
    func testLettersSurviveRoundTripAndOldRulesStillDecode() throws {
        let old = """
        {"name":"Editor","skipWindowless":false,"skipFullscreen":true,"titleContains":"Draft",
         "pauseShortcuts":false,"pauseFullscreen":false}
        """
        var rule = try JSONDecoder().decode(AppRule.self, from: Data(old.utf8))
        XCTAssertNil(rule.letter)
        XCTAssertTrue(rule.skipFullscreen)
        rule.letter = "E"
        XCTAssertEqual(try JSONDecoder().decode(AppRule.self, from: JSONEncoder().encode(rule)), rule)
    }

    func testInitialsAreSecondaryWithinEachVisibilityTier() {
        let data = [Item(appID: "Google Chrome", title: "Project Plan"),
                    Item(appID: "Google Chrome", title: "Project Profile"),
                    Item(appID: "GC", title: "Other", minimized: true),
                    Item(appID: "GCC", title: "Compiler")]
        var filters = Filters()
        filters.hideMinimized = false
        filters.minimizedLast = true
        XCTAssertEqual(filters.results(data, query: "Gc", trusted: true).map(\.title),
                       ["Compiler", "Project Plan", "Project Profile", "Other"])
        XCTAssertEqual(filters.results(data, query: "gc pp", trusted: true).map(\.title),
                       ["Project Plan", "Project Profile"])
        XCTAssertEqual(filters.results(data, query: "gc", trusted: false).count, 3)
        XCTAssertTrue(filters.results(data, query: "pp", trusted: false).isEmpty)
        XCTAssertEqual(filters.results(data, query: " \t ", trusted: true).count, 3)
        XCTAssertTrue(filters.results(data, query: "cp", trusted: true).isEmpty)
        XCTAssertTrue(Selection.matches("Visual Studio Code", query: "vs"))
        XCTAssertTrue(Selection.matches("Visual Studio Code", query: "VSC"))
        XCTAssertTrue(Selection.matches("ZenTarget Release-checklist", query: "zt rc"))
        XCTAssertFalse(Selection.matches("Visual Studio Code", query: "vdo"))
    }
}
