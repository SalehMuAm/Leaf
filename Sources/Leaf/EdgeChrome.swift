import AppKit
import SwiftUI

enum WindowEdge: Hashable { case top, left, right }

/// Where the pointer has to be for each part of the cover to arrive, and how far
/// it can wander before that part leaves again. Coordinates run from the top left.
struct EdgeZones {
    var size: CGSize
    var boardWidth = LeafStyle.boardWidth
    /// The strip, plus anything hanging from it.
    var topReach = LeafStyle.stripHeight
    /// Drawing needs the whole page, so only the outermost pixels respond.
    var isDrawing = false

    func edges(at point: CGPoint, showing shown: Set<WindowEdge>) -> Set<WindowEdge> {
        guard CGRect(origin: .zero, size: size).contains(point) else { return [] }
        if isDrawing {
            let depth: CGFloat = shown.contains(.top) ? LeafStyle.stripHeight : 6
            return point.y <= depth ? [.top] : []
        }
        var result: Set<WindowEdge> = []
        if point.y <= (shown.contains(.top) ? topReach + 20 : LeafStyle.stripHeight) { result.insert(.top) }
        if point.x <= (shown.contains(.left) ? boardWidth + 24 : 32) { result.insert(.left) }
        // The strip runs to the right-hand corner; its buttons must not call the fore-edge.
        if point.x >= size.width - (shown.contains(.right) ? 78 : 26), !result.contains(.top) {
            result.insert(.right)
        }
        return result
    }
}

/// Decides when the cover is over the page. Arrival waits for a short dwell so
/// crossing an edge does not flash; departure waits longer so a slip is forgiven.
@MainActor
final class EdgeChrome: ObservableObject {
    enum Hold: Hashable { case menu, field }

    @Published private(set) var shown: Set<WindowEdge> = []
    /// Something hangs below the strip (the view flap), so the pointer may go there.
    @Published var flapIsOpen = false { didSet { if oldValue != flapIsOpen { settle() } } }

    var isDrawing = false
    var arrivalDelay: Duration = .milliseconds(70)
    var departureDelay: Duration = .milliseconds(220)
    /// Overshooting the window, into the menu bar above it say, is usually a slip.
    var overshootDelay: Duration = .milliseconds(650)
    static let flapHeight: CGFloat = 252

    private var holds: Set<Hold> = []
    private var wanted: Set<WindowEdge> = []
    private var pointer: (point: CGPoint, size: CGSize)?
    private var pending: Task<Void, Never>?
    private var pendingTarget: Set<WindowEdge>?
    private var pendingIsOvershoot = false

    func pointerMoved(to point: CGPoint, in size: CGSize) {
        pointer = (point, size)
        settle()
    }

    func pointerLeft() {
        pointer = nil
        settle()
    }

    func hold(_ reason: Hold, _ active: Bool) {
        if active { holds.insert(reason) } else { holds.remove(reason) }
        settle()
    }

    /// Bring a part in from the keyboard. It stays until the pointer decides otherwise.
    func reveal(_ edge: WindowEdge) {
        cancelPending()
        shown.insert(edge)
        wanted = shown
    }

    /// A new document starts bare, wherever the pointer happens to be resting.
    func dismissAll() {
        cancelPending()
        flapIsOpen = false
        holds.removeAll()
        wanted = []
        pointer = nil
        cancelPending()
        shown = []
    }

    private func settle() {
        if let pointer {
            var zones = EdgeZones(size: pointer.size)
            zones.isDrawing = isDrawing
            if flapIsOpen { zones.topReach = LeafStyle.stripHeight + Self.flapHeight }
            wanted = zones.edges(at: pointer.point, showing: shown)
        } else {
            wanted = []
        }
        let arrivals = wanted.subtracting(shown)
        let target: Set<WindowEdge>
        if !arrivals.isEmpty { target = shown.union(wanted) }
        else if holds.isEmpty { target = wanted }
        else { target = shown }
        guard target != shown else { cancelPending(); return }
        let isOvershoot = pointer == nil
        guard target != pendingTarget || isOvershoot != pendingIsOvershoot else { return }
        pending?.cancel()
        pendingTarget = target
        pendingIsOvershoot = isOvershoot
        let delay = !arrivals.isEmpty ? arrivalDelay : (pointer == nil ? overshootDelay : departureDelay)
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            self.pendingTarget = nil
            self.shown = target
            if !target.contains(.top) { self.flapIsOpen = false }
            self.settle()
        }
    }

    private func cancelPending() {
        pending?.cancel()
        pending = nil
        pendingTarget = nil
    }
}

/// Watches the pointer anywhere in the window without taking part in hit testing.
struct PointerWatcher: NSViewRepresentable {
    let chrome: EdgeChrome

    func makeNSView(context: Context) -> WatcherView { WatcherView(chrome: chrome) }
    func updateNSView(_ view: WatcherView, context: Context) {}

    @MainActor
    final class WatcherView: NSView {
        private let chrome: EdgeChrome
        private var observers: [NSObjectProtocol] = []

        init(chrome: EdgeChrome) {
            self.chrome = chrome
            super.init(frame: .zero)
            // A menu opened from the strip runs its own event loop and sends the
            // pointer outside the window. The strip has to be there when it closes.
            for (name, active) in [(NSMenu.didBeginTrackingNotification, true),
                                   (NSMenu.didEndTrackingNotification, false)] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.chrome.hold(.menu, active) }
                })
            }
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window == nil else { return }
            observers.forEach(NotificationCenter.default.removeObserver)
            observers.removeAll()
        }

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                           owner: self))
        }

        override func mouseEntered(with event: NSEvent) { report(event) }
        override func mouseMoved(with event: NSEvent) { report(event) }
        override func mouseExited(with event: NSEvent) { chrome.pointerLeft() }

        private func report(_ event: NSEvent) {
            chrome.pointerMoved(to: convert(event.locationInWindow, from: nil), in: bounds.size)
        }
    }
}
