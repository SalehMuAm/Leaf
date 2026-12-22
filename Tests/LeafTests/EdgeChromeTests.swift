import AppKit
import XCTest
@testable import Leaf

final class EdgeChromeTests: XCTestCase {
    private let size = CGSize(width: 600, height: 800)

    func testEachEdgeAnswersOnlyNearItself() {
        let zones = EdgeZones(size: size)
        XCTAssertEqual(zones.edges(at: CGPoint(x: 300, y: 400), showing: []), [])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 300, y: 20), showing: []), [.top])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 9, y: 400), showing: []), [.left])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 595, y: 400), showing: []), [.right])
        XCTAssertEqual(zones.edges(at: CGPoint(x: -4, y: 400), showing: []), [])
    }

    func testTheStripsRightCornerDoesNotCallTheForeEdge() {
        XCTAssertEqual(EdgeZones(size: size).edges(at: CGPoint(x: 595, y: 20), showing: []), [.top])
    }

    func testAnOpenBoardStaysWhileThePointerIsOverIt() {
        let zones = EdgeZones(size: size)
        let onTheBoard = CGPoint(x: LeafStyle.boardWidth - 10, y: 400)
        XCTAssertEqual(zones.edges(at: onTheBoard, showing: []), [])
        XCTAssertEqual(zones.edges(at: onTheBoard, showing: [.left]), [.left])
    }

    func testDrawingLeavesTheSidesOfThePageAlone() {
        var zones = EdgeZones(size: size)
        zones.isDrawing = true
        XCTAssertEqual(zones.edges(at: CGPoint(x: 9, y: 400), showing: []), [])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 595, y: 400), showing: []), [])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 300, y: 20), showing: []), [])
        XCTAssertEqual(zones.edges(at: CGPoint(x: 300, y: 3), showing: []), [.top])
    }

    @MainActor func testCrossingAnEdgeQuicklyShowsNothing() async throws {
        let chrome = makeChrome(arrival: 80)
        chrome.pointerMoved(to: CGPoint(x: 300, y: 10), in: size)
        chrome.pointerMoved(to: CGPoint(x: 300, y: 400), in: size)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(chrome.shown, [])
    }

    @MainActor func testTheStripArrivesThenLeaves() async throws {
        let chrome = makeChrome()
        chrome.pointerMoved(to: CGPoint(x: 300, y: 10), in: size)
        try await wait { chrome.shown == [.top] }
        chrome.pointerMoved(to: CGPoint(x: 300, y: 400), in: size)
        try await wait { chrome.shown.isEmpty }
    }

    @MainActor func testOvershootingTheWindowIsForgivenForLonger() async throws {
        let chrome = makeChrome()
        chrome.overshootDelay = .milliseconds(400)
        chrome.reveal(.top)
        chrome.pointerLeft()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(chrome.shown, [.top])
        chrome.pointerMoved(to: CGPoint(x: 300, y: 400), in: size)
        try await wait { chrome.shown.isEmpty }
    }

    @MainActor func testTypingInAFieldKeepsTheBoardUntilItEnds() async throws {
        let chrome = makeChrome()
        chrome.reveal(.left)
        chrome.hold(.field, true)
        chrome.pointerMoved(to: CGPoint(x: 500, y: 400), in: size)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(chrome.shown, [.left])
        chrome.hold(.field, false)
        try await wait { chrome.shown.isEmpty }
    }

    @MainActor func testANewDocumentStartsBare() {
        let chrome = makeChrome()
        chrome.reveal(.left)
        chrome.flapIsOpen = true
        chrome.dismissAll()
        XCTAssertEqual(chrome.shown, [])
        XCTAssertFalse(chrome.flapIsOpen)
    }

    func testTheWindowTakesTheShapeOfThePageAndStaysOnScreen() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 860)
        let current = NSRect(x: 900, y: 100, width: 980, height: 660)
        let tall = PageWindow.frame(for: NSSize(width: 612, height: 792), height: 1100, current: current, visible: visible)
        XCTAssertEqual(tall.width / tall.height, 612.0 / 792.0, accuracy: 0.01)
        XCTAssertTrue(visible.contains(tall))
        let wide = PageWindow.frame(for: NSSize(width: 1920, height: 540), height: 860, current: current, visible: visible)
        XCTAssertTrue(visible.contains(wide))
        XCTAssertGreaterThanOrEqual(wide.height, PageWindow.minimum.height)
    }

    func testExcerptsDropHalfWordsOnlyWhereTheTextWasCut() {
        let text = "e spring\ntides moved the markers toward the riv"
        XCTAssertEqual(SearchHit.excerpt(from: text, around: "markers", cutAtStart: true, cutAtEnd: true),
                       "…spring tides moved the markers toward the…")
        XCTAssertEqual(SearchHit.excerpt(from: "The markers", around: "markers", cutAtStart: false, cutAtEnd: false), "The markers")
        XCTAssertEqual(SearchHit.excerpt(from: "markers", around: "markers", cutAtStart: true, cutAtEnd: true), "markers")
    }

    @MainActor private func makeChrome(arrival: Int = 5) -> EdgeChrome {
        let chrome = EdgeChrome()
        chrome.arrivalDelay = .milliseconds(arrival)
        chrome.departureDelay = .milliseconds(10)
        return chrome
    }

    @MainActor private func wait(file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), file: file, line: line)
    }
}
