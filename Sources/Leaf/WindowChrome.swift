import AppKit
import PDFKit
import SwiftUI

/// Sizes a window to a page, so an open document is the page and nothing else.
enum PageWindow {
    static let minimum = NSSize(width: 540, height: 440)
    static let shelf = NSSize(width: 980, height: 660)

    static func frame(for page: NSSize, height preferredHeight: CGFloat, current: NSRect, visible: NSRect) -> NSRect {
        guard page.width > 0, page.height > 0 else { return current }
        let aspect = page.width / page.height
        var height = min(max(preferredHeight, minimum.height), visible.height)
        var width = height * aspect
        let widest = visible.width * 0.94
        if width > widest {
            width = widest
            height = width / aspect
        }
        return placed(NSSize(width: max(minimum.width, width.rounded(.up)),
                             height: max(minimum.height, height.rounded(.down))),
                      current: current, visible: visible)
    }

    /// Grow from the middle of the old window, then keep the result on screen.
    static func placed(_ size: NSSize, current: NSRect, visible: NSRect) -> NSRect {
        let size = NSSize(width: min(size.width, visible.width), height: min(size.height, visible.height))
        let x = min(max(current.midX - size.width / 2, visible.minX), visible.maxX - size.width)
        let y = min(max(current.maxY - size.height, visible.minY), visible.maxY - size.height)
        return NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size)
    }
}

/// Owns what SwiftUI cannot reach: the window buttons, the window's shape, and
/// the unsaved-changes prompt.
struct WindowChrome: NSViewRepresentable {
    let store: DocumentStore
    let showsButtons: Bool

    func makeCoordinator() -> Coordinator { Coordinator(store) }

    func makeNSView(context: Context) -> NSView {
        let view = HostView()
        view.onWindow = { [coordinator = context.coordinator] in coordinator.attach(to: $0) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        view.window?.isDocumentEdited = store.isModified
        view.window?.representedURL = store.fileURL
        context.coordinator.showButtons(showsButtons)
        context.coordinator.documentDidChange(to: store.document)
    }

    private final class HostView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        private let store: DocumentStore
        private weak var window: NSWindow?
        private var buttonsShown = true
        private var shapedDocument: ObjectIdentifier?
        private var hasAppeared = false
        private var isPlacingButtons = false
        private var buttonObservers: [NSObjectProtocol] = []
        private static let buttonKinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        private static let heightKey = "readingHeight"

        init(_ store: DocumentStore) { self.store = store }

        func attach(to window: NSWindow) {
            guard self.window !== window else { return }
            self.window = window
            DispatchQueue.main.async { [self] in
                window.delegate = self
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.titlebarSeparatorStyle = .none
                window.styleMask.insert(.fullSizeContentView)
                window.isMovableByWindowBackground = false
                window.setFrameAutosaveName("LeafReader")
                holdButtonsInPlace()
                applyButtons(animated: false)
                documentDidChange(to: store.document)
            }
        }

        // MARK: Window buttons

        func showButtons(_ shown: Bool) {
            guard shown != buttonsShown else { return }
            buttonsShown = shown
            applyButtons(animated: true)
        }

        private func applyButtons(animated: Bool) {
            guard let window, let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
            let fullScreen = window.styleMask.contains(.fullScreen)
            let alpha: CGFloat = buttonsShown || fullScreen ? 1 : 0
            guard !fullScreen, let container = titlebar.superview else {
                window.standardWindowButton(.closeButton)?.superview?.subviews.forEach { fade($0, to: 1, animated: false) }
                return
            }
            placeButtons(titlebar: titlebar, container: container)
            for kind in Self.buttonKinds {
                if let button = window.standardWindowButton(kind) { fade(button, to: alpha, animated: animated) }
            }
        }

        /// Centres the buttons in the strip rather than in the shorter system bar.
        /// Moving one makes AppKit lay the bar out again and put the others back, so
        /// this repeats until they all hold.
        private func placeButtons(titlebar: NSView, container: NSView) {
            guard let window, !isPlacingButtons else { return }
            isPlacingButtons = true
            defer { isPlacingButtons = false }
            let height = LeafStyle.stripHeight
            let bar = NSRect(x: 0, y: container.bounds.height - height, width: container.bounds.width, height: height)
            for _ in 0..<4 {
                var settled = titlebar.frame == bar
                if !settled { titlebar.frame = bar }
                for (index, kind) in Self.buttonKinds.enumerated() {
                    guard let button = window.standardWindowButton(kind) else { continue }
                    let origin = NSPoint(x: 16 + CGFloat(index) * 20, y: ((height - button.frame.height) / 2).rounded())
                    if button.frame.origin != origin {
                        button.setFrameOrigin(origin)
                        settled = false
                    }
                }
                if settled { return }
            }
        }

        /// AppKit also restores its own layout later, whenever the bar is redrawn.
        private func holdButtonsInPlace() {
            guard let window, let titlebar = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
            buttonObservers.forEach(NotificationCenter.default.removeObserver)
            buttonObservers = ([titlebar] + Self.buttonKinds.compactMap { window.standardWindowButton($0) }).map { view in
                view.postsFrameChangedNotifications = true
                return NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: nil) { [weak self, weak titlebar] _ in
                    MainActor.assumeIsolated {
                        guard let self, let titlebar, let container = titlebar.superview,
                              self.window?.styleMask.contains(.fullScreen) == false else { return }
                        self.placeButtons(titlebar: titlebar, container: container)
                    }
                }
            }
        }

        /// The system restyles the bar as a whole, so each button carries its own fade.
        private func fade(_ view: NSView, to alpha: CGFloat, animated: Bool) {
            guard view.alphaValue != alpha else { return }
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    // In with the strip; out ahead of it, so they are never left on the page.
                    context.duration = alpha > 0 ? 0.26 : 0.12
                    context.timingFunction = CAMediaTimingFunction(name: alpha > 0 ? .easeIn : .easeOut)
                    view.animator().alphaValue = alpha
                }
            } else {
                view.alphaValue = alpha
            }
        }

        func windowDidResize(_ notification: Notification) { applyButtons(animated: false) }
        func windowDidBecomeKey(_ notification: Notification) { applyButtons(animated: false) }
        func windowDidResignKey(_ notification: Notification) { applyButtons(animated: false) }
        func windowDidEnterFullScreen(_ notification: Notification) {
            store.isFullScreen = true
            applyButtons(animated: false)
        }
        func windowDidExitFullScreen(_ notification: Notification) {
            store.isFullScreen = false
            applyButtons(animated: false)
        }

        // MARK: Window shape

        func documentDidChange(to document: PDFDocument?) {
            let identity = document.map(ObjectIdentifier.init)
            guard let window, shapedDocument != identity || !hasAppeared else { return }
            let isFirst = !hasAppeared
            let wasReading = shapedDocument != nil
            hasAppeared = true
            shapedDocument = identity
            guard document != nil || wasReading || isFirst else { return }
            DispatchQueue.main.async {
                guard !window.styleMask.contains(.fullScreen), let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
                let frame: NSRect
                if let page = document?.page(at: 0) {
                    let saved = UserDefaults.standard.double(forKey: Self.heightKey)
                    frame = PageWindow.frame(for: page.displayedSize(for: .cropBox), height: saved > 0 ? saved : min(visible.height, 1100),
                                             current: window.frame, visible: visible)
                } else {
                    frame = PageWindow.placed(PageWindow.shelf, current: window.frame, visible: visible)
                }
                let animate = !isFirst && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                window.setFrame(frame, display: true, animate: animate)
            }
        }

        /// A height chosen by hand becomes the height the next document opens at.
        func windowDidEndLiveResize(_ notification: Notification) {
            guard let window, store.document != nil else { return }
            UserDefaults.standard.set(Double(window.frame.height), forKey: Self.heightKey)
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool { store.confirmDiscardIfNeeded() }
    }
}

extension PDFPage {
    /// The page as it is seen, with its rotation applied.
    func displayedSize(for box: PDFDisplayBox) -> NSSize {
        let size = bounds(for: box).size
        return rotation % 180 == 0 ? size : NSSize(width: size.height, height: size.width)
    }
}

/// Lets the strip and the shelf stand in for the title bar they replace.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            guard event.clickCount == 2 else { window?.performDrag(with: event); return }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window?.performMiniaturize(nil)
            case "None": break
            default: window?.performZoom(nil)
            }
        }
    }
}
