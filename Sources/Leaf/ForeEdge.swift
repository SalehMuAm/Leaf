import AppKit
import PDFKit
import SwiftUI

/// Maps between pages and the leaves drawn at the right-hand edge. A long book has
/// more pages than the window has room for, so one leaf can stand for several.
struct ForeEdgeLayout: Equatable {
    let pageCount: Int
    let leafCount: Int
    let step: CGFloat
    let top: CGFloat

    init(pageCount: Int, height: CGFloat) {
        self.pageCount = pageCount
        let room = max(0, height - 48)
        let thinnest: CGFloat = 3
        leafCount = max(1, min(pageCount, Int(room / thinnest)))
        step = min(12, max(thinnest, room / CGFloat(leafCount)))
        top = (height - step * CGFloat(leafCount)) / 2
    }

    func page(at y: CGFloat) -> Int {
        guard pageCount > 1 else { return 0 }
        let position = (y - top) / (step * CGFloat(leafCount))
        return min(pageCount - 1, max(0, Int(position * CGFloat(pageCount))))
    }

    func leaf(of page: Int) -> Int {
        guard pageCount > 0 else { return 0 }
        return min(leafCount - 1, max(0, page * leafCount / pageCount))
    }

    func y(of page: Int) -> CGFloat { top + (CGFloat(leaf(of: page)) + 0.5) * step }
}

/// The stack of page edges you would put a thumb on. Leaves swell under the
/// pointer, marked pages show their colour, and dragging riffles through the book.
struct ForeEdge: View {
    @ObservedObject var store: DocumentStore
    let isShown: Bool
    @State private var pointer: CGFloat?
    /// Where the leaves are lifted, kept while they settle after the pointer has gone.
    @State private var lift: CGFloat = 0
    @State private var liftAmount: CGFloat = 0
    @State private var markedPages: Set<Int> = []
    @State private var preview: NSImage?
    @State private var showsFolio = false
    @State private var folioTask: Task<Void, Never>?
    @State private var lastDocument: ObjectIdentifier?

    private let restWidth: CGFloat = 16
    private let swell: CGFloat = 34

    var body: some View {
        GeometryReader { geometry in
            let layout = ForeEdgeLayout(pageCount: store.pageCount, height: geometry.size.height)
            ZStack(alignment: .topTrailing) {
                Drawer(edge: .trailing, isOpen: isShown, travel: restWidth + 12) {
                    leaves(layout)
                        .frame(width: restWidth + swell + 10)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            if case .active(let point) = phase { touch(at: point.y) } else { letGo() }
                        }
                        .gesture(DragGesture(minimumDistance: 0).onChanged { riffle(to: $0.location.y, layout) })
                }
                if isShown, let pointer { peek(at: pointer, layout, height: geometry.size.height).transition(.opacity) }
                if !isShown, showsFolio {
                    folio.offset(y: min(max(layout.y(of: store.currentPageIndex) - 13, 8), geometry.size.height - 34))
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .animation(.easeOut(duration: 0.14), value: pointer == nil)
        .animation(.easeOut(duration: 0.18), value: showsFolio)
        .onChange(of: isShown) { _, shown in if !shown { letGo() } }
        .task(id: "\(isShown)-\(store.pageRevision)-\(store.isModified)") { if isShown { await findMarks() } }
        .onChange(of: store.currentPageIndex) { _, _ in flashFolio() }
        .onAppear { lastDocument = store.document.map(ObjectIdentifier.init) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page edges")
        .accessibilityValue("Page \(store.currentPageIndex + 1) of \(store.pageCount)")
        .accessibilityAdjustableAction { $0 == .increment ? store.nextPage() : store.previousPage() }
    }

    private func leaves(_ layout: ForeEdgeLayout) -> some View {
        LeafStack(layout: layout, current: layout.leaf(of: store.currentPageIndex),
                  marks: Set(markedPages.map(layout.leaf)), color: store.cloth.mark,
                  restWidth: restWidth, swell: swell, lift: lift, amount: liftAmount)
    }

    private func touch(at y: CGFloat) {
        lift = y
        pointer = y
        if liftAmount != 1 { withAnimation(.smooth(duration: 0.22)) { liftAmount = 1 } }
    }

    private func letGo() {
        pointer = nil
        withAnimation(.smooth(duration: 0.26)) { liftAmount = 0 }
    }

    private func peek(at y: CGFloat, _ layout: ForeEdgeLayout, height: CGFloat) -> some View {
        let page = layout.page(at: y)
        let section = SectionIndex(store.document).title(for: page)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if let preview { Image(nsImage: preview).resizable().scaledToFit() } else { Color.white }
            }
            .frame(width: 124, height: 160).background(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(page + 1)").font(LeafStyle.stamp(24)).monospacedDigit()
                if let section { Text(section).font(.system(size: 11, weight: .medium)).lineLimit(2) }
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .frame(width: 124, alignment: .leading)
            .background(ClothSurface(cloth: store.cloth)).foregroundStyle(store.cloth.ink)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.36), radius: 12, y: 4)
        .offset(x: -(restWidth + swell + 14), y: min(max(y - 90, 10), max(10, height - 232)))
        .allowsHitTesting(false)
        .task(id: page) {
            preview = store.document?.page(at: page)?.thumbnail(of: NSSize(width: 248, height: 320), for: .cropBox)
        }
    }

    /// While reading, a page turn is acknowledged here for a moment, then gone.
    private var folio: some View {
        Text("\(store.currentPageIndex + 1)")
            .font(LeafStyle.stamp(17)).monospacedDigit()
            .foregroundStyle(store.cloth.ink)
            .padding(.leading, 9).padding(.trailing, 8).frame(height: 26)
            .background(ClothSurface(cloth: store.cloth))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3))
            .allowsHitTesting(false)
    }

    private func riffle(to y: CGFloat, _ layout: ForeEdgeLayout) {
        touch(at: y)
        let page = layout.page(at: y)
        guard page != store.currentPageIndex else { return }
        store.goToPage(index: page)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func flashFolio() {
        let document = store.document.map(ObjectIdentifier.init)
        defer { lastDocument = document }
        guard document == lastDocument, !isShown else { return }
        showsFolio = true
        folioTask?.cancel()
        folioTask = Task {
            try? await Task.sleep(for: .milliseconds(900))
            if !Task.isCancelled { showsFolio = false }
        }
    }

    private func findMarks() async {
        guard let document = store.document else { markedPages = []; return }
        let kinds: Set<String> = ["Highlight", "Underline", "StrikeOut", "Text", "FreeText", "Ink", "Square", "Circle", "Line"]
        var found: Set<Int> = []
        for index in 0..<document.pageCount {
            if index % 24 == 23 { await Task.yield() }
            guard !Task.isCancelled, document === store.document else { return }
            if document.page(at: index)?.annotations.contains(where: { kinds.contains($0.type ?? "") }) == true { found.insert(index) }
        }
        markedPages = found
    }
}

/// The drawn stack. Animatable, so the leaves rise and settle instead of snapping.
private struct LeafStack: View, Animatable {
    let layout: ForeEdgeLayout
    let current: Int
    let marks: Set<Int>
    let color: Color
    let restWidth: CGFloat
    let swell: CGFloat
    let lift: CGFloat
    var amount: CGFloat
    var animatableData: CGFloat { get { amount } set { amount = newValue } }

    var body: some View {
        Canvas { context, size in
            func width(_ leaf: Int) -> CGFloat {
                let distance = (layout.top + (CGFloat(leaf) + 0.5) * layout.step - lift) / 30
                return restWidth + swell * amount * exp(-distance * distance)
            }
            var block = Path()
            for leaf in 0..<layout.leafCount {
                block.addRect(CGRect(x: size.width - width(leaf), y: layout.top + CGFloat(leaf) * layout.step,
                                     width: width(leaf), height: layout.step + 0.5))
            }
            context.drawLayer { shadowed in
                shadowed.addFilter(.shadow(color: .black.opacity(0.32), radius: 7, x: -2))
                shadowed.fill(block, with: .color(Color(nsColor: NSColor(leafHex: 0xF7F5F0))))
            }
            for leaf in 0..<layout.leafCount {
                let y = layout.top + CGFloat(leaf) * layout.step
                let edge = CGRect(x: size.width - width(leaf), y: y, width: width(leaf), height: 0.75)
                context.fill(Path(edge), with: .color(Color(nsColor: NSColor(leafHex: 0x9B958A))))
                if leaf == current || marks.contains(leaf) {
                    let inset = leaf == current ? 0 : width(leaf) * 0.45
                    context.fill(Path(CGRect(x: size.width - width(leaf) + inset, y: y, width: width(leaf) - inset,
                                             height: max(2.5, layout.step))),
                                 with: .color(leaf == current ? color : LeafStyle.marigold))
                }
            }
        }
    }
}
