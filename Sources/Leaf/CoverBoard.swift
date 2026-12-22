import AppKit
import PDFKit
import SwiftUI

enum BoardTab: String, CaseIterable, Identifiable {
    case contents = "Contents", pages = "Pages", find = "Find"
    var id: Self { self }
}

/// The front cover, hinged on the left edge of the window. It carries what a cover
/// and its first pages carry: the title, the contents, and a way to look things up.
struct CoverBoard: View {
    @ObservedObject var store: DocumentStore
    @Binding var tab: BoardTab
    var searchFocused: FocusState<Bool>.Binding

    private var cloth: Cloth { store.cloth }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(store.documentTitle.spineTitle)
                .font(LeafStyle.stamp(38)).lineSpacing(-7).lineLimit(4).minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20).padding(.top, LeafStyle.stripHeight + 20)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 14) {
                ForEach(BoardTab.allCases) { item in
                    Button { tab = item } label: {
                        Text(item.rawValue).font(.system(size: 13, weight: tab == item ? .bold : .medium))
                            .lineLimit(1).fixedSize()
                            .opacity(tab == item ? 1 : 0.76)
                            .padding(.vertical, 7)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(cloth.ink).frame(height: 2).opacity(tab == item ? 1 : 0)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
                Spacer()
                Button { store.showSidebar.toggle() } label: {
                    Image(systemName: store.showSidebar ? "pin.fill" : "pin")
                }
                .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.showSidebar))
                .help(store.showSidebar ? "Let the cover close (⌃⌘S)" : "Keep the cover open (⌃⌘S)")
                .accessibilityLabel("Keep the cover open")
                .accessibilityAddTraits(store.showSidebar ? .isSelected : [])
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.top, 20).padding(.bottom, 8)

            Group {
                switch tab {
                case .contents: contents
                case .pages: pages
                case .find: find
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(cloth.ink)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(ClothSurface(cloth: cloth))
        // The hinge: a groove pressed into the cloth beside the spine.
        .overlay(alignment: .leading) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 7)
                Rectangle().fill(.black.opacity(0.20)).frame(width: 2)
                Rectangle().fill(.white.opacity(0.10)).frame(width: 1)
            }
            .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(store.showSidebar ? 0 : 0.34), radius: 16, x: 7)
    }

    @ViewBuilder private var contents: some View {
        if let root = store.document?.outlineRoot, root.numberOfChildren > 0 {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<root.numberOfChildren, id: \.self) { index in
                        if let item = root.child(at: index) { OutlineRow(item: item, store: store) }
                    }
                }.padding(.horizontal, 12).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        } else {
            message("This PDF has no contents list.", action: "Browse its pages") { tab = .pages }
        }
    }

    private var pages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                    ForEach(0..<store.pageCount, id: \.self) { index in
                        PageThumbnail(store: store, index: index).id(index)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 24)
            }
            .scrollIndicators(.never)
            .onChange(of: store.currentPageIndex) { _, index in proxy.scrollTo(index) }
            .onAppear { proxy.scrollTo(store.currentPageIndex, anchor: .center) }
        }
    }

    private var find: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                TextField("", text: $store.searchQuery, prompt: Text("A word or phrase").foregroundColor(cloth.ink.opacity(0.66)))
                    .textFieldStyle(.plain).font(.system(size: 15, weight: .medium)).focused(searchFocused)
                    .onSubmit { store.nextSearchResult() }
                    .accessibilityLabel("Find in document")
                if store.isSearching {
                    ProgressView().controlSize(.mini).tint(cloth.ink)
                } else if !store.searchQuery.isEmpty {
                    Button { store.searchQuery = ""; store.performSearch() } label: { Image(systemName: "xmark") }
                        .buttonStyle(StampedButtonStyle(cloth: cloth, width: 24)).accessibilityLabel("Clear")
                }
            }
            .frame(height: 32)
            .overlay(alignment: .bottom) { Rectangle().fill(cloth.ink.opacity(searchFocused.wrappedValue ? 1 : 0.5)).frame(height: 1.5) }
            .padding(.horizontal, 20)
            .task(id: store.searchQuery) {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                store.performSearch()
            }
            if !store.searchQuery.isEmpty && !store.isSearching {
                HStack(spacing: 2) {
                    Text(resultSummary).font(.system(size: 12)).monospacedDigit()
                    Spacer()
                    Button(action: store.previousSearchResult) { Image(systemName: "chevron.up") }
                        .help("Previous match (⇧⌘G)").accessibilityLabel("Previous match")
                    Button(action: store.nextSearchResult) { Image(systemName: "chevron.down") }
                        .help("Next match (⌘G)").accessibilityLabel("Next match")
                }
                .buttonStyle(StampedButtonStyle(cloth: cloth, width: 24))
                .disabled(store.searchResults.isEmpty)
                .padding(.leading, 20).padding(.trailing, 12).padding(.top, 8)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(store.searchResults.enumerated()), id: \.element.id) { index, hit in
                        Button { store.selectSearchResult(index) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(hit.excerpt).lineLimit(3).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text("\(hit.pageIndex + 1)").monospacedDigit()
                            }
                            .font(.system(size: 12))
                            .padding(8)
                            .background(store.activeSearchIndex == index ? cloth.ink.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 4))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Page \(hit.pageIndex + 1), \(hit.excerpt)")
                    }
                }.padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 20)
            }
            .scrollIndicators(.never)
        }
        .padding(.top, 4)
    }

    private var resultSummary: String {
        let count = store.searchResults.count
        guard count > 0 else { return "Nothing found" }
        if let active = store.activeSearchIndex { return "\(active + 1) of \(count)" }
        return count == 1 ? "1 match" : "\(count) matches"
    }

    private func message(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 13))
            Button(action, action: perform)
                .buttonStyle(.plain).font(.system(size: 13, weight: .bold)).underline()
        }
        .padding(.horizontal, 20).padding(.top, 8)
    }
}

extension String {
    /// File names carry separators that lettering on a cover would not.
    var spineTitle: String {
        let words = split(whereSeparator: { $0 == "_" || $0.isWhitespace })
        return words.isEmpty ? self : words.joined(separator: " ")
    }
}

/// A board turning on its left edge until it lies flat over the page.
private struct CoverSwing: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }

    func body(content: Content) -> some View {
        content
            .overlay(Color.black.opacity(min(0.5, abs(angle) / 130)).allowsHitTesting(false))
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
    }
}

extension AnyTransition {
    static var coverSwing: AnyTransition {
        .modifier(active: CoverSwing(angle: -88), identity: CoverSwing(angle: 0))
    }
}

private struct PageThumbnail: View {
    @ObservedObject var store: DocumentStore
    let index: Int
    @State private var image: NSImage?

    private var selected: Bool { store.currentPageIndex == index }
    var body: some View {
        Button { store.goToPage(index: index) } label: {
            VStack(spacing: 6) {
                Group {
                    if let image { Image(nsImage: image).resizable().scaledToFit() }
                    else { Rectangle().fill(.white).aspectRatio(0.707, contentMode: .fit) }
                }
                .padding(3)
                .overlay(Rectangle().strokeBorder(store.cloth.ink, lineWidth: selected ? 3 : 0))
                Text("\(index + 1)").font(.system(size: 12, weight: selected ? .bold : .regular)).monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(index + 1)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .task(id: "\(store.pageRevision)-\(store.document.map { "\(ObjectIdentifier($0))" } ?? "")") {
            image = store.document?.page(at: index)?.thumbnail(of: NSSize(width: 220, height: 300), for: .cropBox)
        }
    }
}

/// PDFKit keeps outline destinations alive when their page is removed. Resolve
/// against the current document before displaying or navigating to an index.
struct OutlineLocation {
    let destination: PDFDestination
    let pageIndex: Int

    init?(_ item: PDFOutline, in document: PDFDocument?) {
        guard let document,
              let destination = item.destination ?? (item.action as? PDFActionGoTo)?.destination,
              let page = destination.page else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound, (0..<document.pageCount).contains(index) else { return nil }
        self.destination = destination
        pageIndex = index
    }
}

/// Top-level sections with the page each starts on, for naming a place in the book.
struct SectionIndex {
    private let starts: [(page: Int, title: String)]

    init(_ document: PDFDocument?) {
        guard let document, let root = document.outlineRoot else { starts = []; return }
        starts = (0..<root.numberOfChildren).compactMap { index in
            guard let item = root.child(at: index), let title = item.label,
                  let location = OutlineLocation(item, in: document) else { return nil }
            return (location.pageIndex, title)
        }.sorted { $0.page < $1.page }
    }

    func title(for page: Int) -> String? { starts.last { $0.page <= page }?.title }
}

private struct OutlineRow: View {
    let item: PDFOutline
    @ObservedObject var store: DocumentStore
    @State private var expanded = false
    @State private var hovering = false

    private var location: OutlineLocation? { OutlineLocation(item, in: store.document) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    guard let location else { return }
                    store.goToPage(index: location.pageIndex)
                    store.pdfView?.go(to: location.destination)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.label ?? "Untitled section").lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                        if let location { Text("\(location.pageIndex + 1)").monospacedDigit().opacity(0.8) }
                    }
                    .font(.system(size: 13)).padding(.vertical, 7).padding(.horizontal, 8).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(location == nil).help(item.label ?? "Untitled section")
                if item.numberOfChildren > 0 {
                    Button { expanded.toggle() } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .bold))
                    }
                    .buttonStyle(StampedButtonStyle(cloth: store.cloth, width: 22))
                    .accessibilityLabel(expanded ? "Collapse section" : "Expand section")
                }
            }
            .background(hovering ? store.cloth.ink.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 4))
            .onHover { hovering = $0 }
            if expanded {
                ForEach(0..<item.numberOfChildren, id: \.self) { index in
                    if let child = item.child(at: index) {
                        OutlineRow(item: child, store: store).padding(.leading, 12)
                    }
                }
            }
        }
    }
}
