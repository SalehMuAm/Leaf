import AppKit
import PDFKit
import XCTest
@testable import Leaf

/// Pages of different sizes, in a window that is not the shape of any of them.
@MainActor final class ContinuousScrollTests: XCTestCase {
    private var window: NSWindow!
    private var store: DocumentStore!
    private var view: LeafPDFView!

    override func setUp() async throws {
        _ = NSApplication.shared
        let data = NSMutableData()
        let context = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data)), mediaBox: nil, nil))
        for index in 0..<8 {
            var box = CGRect(x: 0, y: 0, width: 500 + CGFloat(index % 3) * 60, height: 700 - CGFloat(index % 2) * 120)
            context.beginPage(mediaBox: &box)
            context.endPage()
        }
        context.closePDF()
        store = DocumentStore()
        store.document = try XCTUnwrap(PDFDocument(data: data as Data))
        view = LeafPDFView(frame: CGRect(x: 0, y: 0, width: 900, height: 700))
        window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.store = store
        store.pdfView = view
        view.minScaleFactor = 0.1
        view.maxScaleFactor = 8
        view.synchronize(with: store)
    }

    override func tearDown() async throws {
        window.close()
        window = nil
        view = nil
        store = nil
    }

    func testPassingOntoAnotherPageKeepsTheScaleAndThePlace() throws {
        for fit in [FitMode.page, .height] {
            try show(.vertical, fit: fit)
            let clip = try clip()
            let scale = view.scaleFactor
            for _ in 0..<5 {
                clip.scroll(to: NSPoint(x: clip.bounds.minX, y: clip.bounds.minY - 260))
                let place = clip.bounds.origin
                view.pageDidTurn()
                settle()
                XCTAssertEqual(view.scaleFactor, scale, accuracy: 0.0001)
                XCTAssertEqual(clip.bounds.minY, place.y, accuracy: 0.5)
            }
        }
    }

    func testChangingLayoutKeepsThePage() throws {
        try show(.vertical, fit: .page)
        let page = try XCTUnwrap(store.document?.page(at: 5))
        view.go(to: page)
        settle()
        try show(.horizontal, fit: .page, from: page)
        XCTAssertEqual(view.currentPage, page)
        try show(.vertical, fit: .page, from: page)
        XCTAssertEqual(view.currentPage, page)
    }

    func testAnUpAndDownWheelTravelsAlongASidewaysRow() throws {
        try show(.horizontal, fit: .page)
        let turned = view.turnedForRow(try wheel(down: -30))
        let geometry = "scale \(view.scaleFactor), document \(view.documentView?.frame ?? .zero), clip \(try clip().bounds)"
        XCTAssertEqual(turned.scrollingDeltaX, -30, accuracy: 0.01, geometry)
        XCTAssertEqual(turned.scrollingDeltaY, 0, accuracy: 0.01, geometry)
        try show(.vertical, fit: .page)
        XCTAssertEqual(view.turnedForRow(try wheel(down: -30)).scrollingDeltaY, -30, accuracy: 0.01)
    }

    func testAPageTallerThanTheWindowStillScrollsUpAndDownInARow() throws {
        try show(.horizontal, fit: .page)
        store.fitMode = .custom
        view.scaleFactor = 3
        settle()
        XCTAssertFalse(view.visiblePages.isEmpty)
        XCTAssertEqual(view.turnedForRow(try wheel(down: -30)).scrollingDeltaY, -30, accuracy: 0.01)
    }

    private func show(_ layout: ReadingLayout, fit: FitMode, from page: PDFPage? = nil) throws {
        store.fitMode = fit
        if let page, let index = store.document?.index(for: page) { store.currentPageIndex = index }
        view.applyReadingLayout(layout)
        view.layoutSubtreeIfNeeded()
        settle()
    }

    private func clip() throws -> NSClipView {
        try XCTUnwrap(view.documentView?.enclosingScrollView?.contentView)
    }

    private func wheel(down: Int32) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                          wheel1: down, wheel2: 0, wheel3: 0))
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.06)) }
}
