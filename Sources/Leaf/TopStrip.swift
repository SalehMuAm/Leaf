import SwiftUI

/// Everything a title bar and two toolbars used to do, in one band of cloth.
struct TopStrip: View {
    @ObservedObject var store: DocumentStore
    @ObservedObject var chrome: EdgeChrome
    var pageFieldFocused: FocusState<Bool>.Binding
    let isPinned: Bool
    let find: () -> Void
    let addTextBox: () -> Void
    let extract: () -> Void
    @State private var pageEntry = ""

    private var cloth: Cloth { store.cloth }

    var body: some View {
        HStack(spacing: 2) {
            Button(action: store.closeDocument) { Image(systemName: "books.vertical") }
                .buttonStyle(StampedButtonStyle(cloth: cloth))
                .help("Back to the shelf").accessibilityLabel("Back to the shelf")

            Text(store.documentTitle)
                .font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .padding(.leading, 6)
                .help(store.fileURL?.path ?? store.documentTitle)
                .allowsHitTesting(false)
            if store.isModified {
                Button("Save") { store.save() }
                    .buttonStyle(StampedButtonStyle(cloth: cloth, width: nil))
                    .help("Save changes (⌘S)").accessibilityLabel("Save changes")
            }
            Spacer(minLength: 8)

            folio
            Button(action: find) { Image(systemName: "magnifyingglass") }
                .buttonStyle(StampedButtonStyle(cloth: cloth))
                .help("Find (⌘F)").accessibilityLabel("Find in document")
            Button { chrome.flapIsOpen.toggle() } label: { Image(systemName: "textformat.size") }
                .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: chrome.flapIsOpen))
                .help("Page size, layout and background").accessibilityLabel("View options")
            Button {
                chrome.flapIsOpen = false
                if store.isMarking { store.endDrawing() } else { store.isMarking = true }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "pencil.and.ruler")
                    Text("Tools").fixedSize()
                }
            }
                .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.isMarking, width: nil))
                .help("Highlight, notes, text boxes, pen and shapes").accessibilityLabel("Tools")
                .accessibilityAddTraits(store.isMarking ? .isSelected : [])
            moreMenu
        }
        .foregroundStyle(cloth.ink)
        .padding(.leading, store.isFullScreen ? 12 : 82).padding(.trailing, 10)
        .frame(height: LeafStyle.stripHeight)
        .background(WindowDragArea())
        .background(ClothSurface(cloth: cloth))
        .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.22)).frame(height: 1) }
        .shadow(color: .black.opacity(isPinned ? 0 : 0.28), radius: 9, y: 3)
        .overlay(alignment: .topTrailing) {
            if chrome.flapIsOpen {
                ViewFlap(store: store)
                    .padding(.trailing, 10)
                    .offset(y: LeafStyle.stripHeight)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: chrome.flapIsOpen)
        .onAppear { pageEntry = "\(store.currentPageIndex + 1)" }
        .onChange(of: store.currentPageIndex) { _, index in pageEntry = "\(index + 1)" }
    }

    private var folio: some View {
        HStack(spacing: 0) {
            Button(action: store.previousPage) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold)) }
                .buttonStyle(StampedButtonStyle(cloth: cloth, width: 20))
                .disabled(store.currentPageIndex == 0)
                .help("Previous page (←)").accessibilityLabel("Previous page")
            TextField("Page", text: $pageEntry)
                .textFieldStyle(.plain).multilineTextAlignment(.trailing)
                .frame(width: CGFloat(max(2, "\(store.pageCount)".count)) * 9 + 2)
                .focused(pageFieldFocused)
                .help("Type a page number").accessibilityLabel("Current page")
                .onSubmit {
                    if let number = Int(pageEntry) { store.goToPage(index: number - 1) }
                    pageEntry = "\(store.currentPageIndex + 1)"
                    pageFieldFocused.wrappedValue = false
                }
            Text(" / \(store.pageCount)").opacity(0.78).fixedSize()
                .accessibilityLabel("of \(store.pageCount) pages")
            Button(action: store.nextPage) { Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)) }
                .buttonStyle(StampedButtonStyle(cloth: cloth, width: 20))
                .disabled(store.currentPageIndex >= store.pageCount - 1)
                .help("Next page (→)").accessibilityLabel("Next page")
        }
        .font(.system(size: 13, weight: .medium)).monospacedDigit()
        .padding(.trailing, 6)
    }

    private var moreMenu: some View {
        Menu {
            Button("Open…", action: store.openPanel)
            Button("Save As…") { store.saveAs() }
            Button("Print…", action: store.printDocument)
            Divider()
            Button("Add Text Box…", action: addTextBox)
            Divider()
            Button("Rotate Page Clockwise", action: store.rotateCurrentPage)
            Button("Insert Pages from PDF…", action: store.insertPages)
            Button("Extract Pages…", action: extract).disabled(!store.canExtractPages)
            Button("Delete Current Page…", role: .destructive, action: store.deleteCurrentPage)
                .disabled(store.pageCount <= 1)
        } label: { Image(systemName: "ellipsis") }
        .menuStyle(.button).menuIndicator(.hidden)
        .buttonStyle(StampedButtonStyle(cloth: cloth))
        .fixedSize()
        .help("More").accessibilityLabel("More")
    }
}

/// A flap of the same cloth that folds down from the strip with the reading settings.
private struct ViewFlap: View {
    @ObservedObject var store: DocumentStore
    private var cloth: Cloth { store.cloth }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row("Size") {
                Button(action: store.zoomOut) { Image(systemName: "minus") }
                    .buttonStyle(StampedButtonStyle(cloth: cloth)).help("Zoom out (⌘−)").accessibilityLabel("Zoom out")
                Button("\(store.zoomPercent)%") { store.setFitMode(.actual) }
                    .monospacedDigit()
                    .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.fitMode == .actual, width: 52))
                    .help("Actual size (⌘3)").accessibilityLabel("Actual size, now \(store.zoomPercent) percent")
                Button(action: store.zoomIn) { Image(systemName: "plus") }
                    .buttonStyle(StampedButtonStyle(cloth: cloth)).help("Zoom in (⌘+)").accessibilityLabel("Zoom in")
            }
            row("Fit") {
                ForEach([FitMode.page, .width, .height]) { mode in
                    Button(mode.rawValue.capitalized) { store.setFitMode(mode) }
                        .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.fitMode == mode, width: nil))
                        .help(mode.label).accessibilityLabel(mode.label)
                        .accessibilityAddTraits(store.fitMode == mode ? .isSelected : [])
                }
            }
            HStack(spacing: 0) {
                ForEach(ReadingLayout.allCases) { layout in
                    Button { store.setLayout(layout) } label: {
                        ToolLabel(title: layout.caption, symbol: layout.systemImage).frame(maxWidth: .infinity)
                    }
                        .buttonStyle(ToolCellStyle(cloth: cloth, isOn: store.layout == layout))
                        .help(layout.label).accessibilityLabel(layout.label)
                        .accessibilityAddTraits(store.layout == layout ? .isSelected : [])
                }
            }
            row("Around the page") {
                ForEach(CanvasTheme.allCases) { theme in
                    Button { store.canvasTheme = theme } label: {
                        Circle().fill(Color(nsColor: theme.backgroundColor(for: cloth))).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(cloth.ink.opacity(0.55), lineWidth: 1))
                            .padding(3)
                            .overlay(Circle().strokeBorder(cloth.ink, lineWidth: store.canvasTheme == theme ? 2 : 0))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(theme.label).accessibilityLabel(theme.label)
                    .accessibilityAddTraits(store.canvasTheme == theme ? .isSelected : [])
                }
            }
            Rectangle().fill(cloth.ink.opacity(0.22)).frame(height: 1)
            Button { store.keepsControlsInView.toggle() } label: {
                HStack {
                    Text("Keep controls in view")
                    Spacer()
                    Image(systemName: "checkmark").opacity(store.keepsControlsInView ? 1 : 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Stop hiding this strip (⇧⌘F)")
            .accessibilityAddTraits(store.keepsControlsInView ? .isSelected : [])
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(cloth.ink)
        .padding(16).frame(width: 316)
        .background(ClothSurface(cloth: cloth))
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6))
        .shadow(color: .black.opacity(0.32), radius: 14, y: 8)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 2) {
            Text(title).opacity(0.82)
            Spacer()
            content()
        }
        .frame(height: 28)
    }
}
