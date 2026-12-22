import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct ReaderView: View {
    private enum Sheet: String, Identifiable {
        case note, textBox, extraction
        var id: String { rawValue }
    }
    @ObservedObject var store: DocumentStore
    @StateObject private var chrome = EdgeChrome()
    @State private var boardTab: BoardTab = .contents
    @State private var activeSheet: Sheet?
    @State private var textBoxToEdit: PDFAnnotation?
    @State private var pendingExtraction: [Int]?
    @State private var noteText = ""
    @State private var noteValidationMessage: String?
    @State private var isDropTarget = false
    @FocusState private var searchFocused: Bool
    @FocusState private var pageFieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    // Controls that only a pointer can summon would be lost to VoiceOver.
    private var stripPinned: Bool { store.keepsControlsInView || voiceOver }
    private var stripShown: Bool {
        stripPinned || chrome.shown.contains(.top) || chrome.shown.contains(.left)
    }
    private var boardShown: Bool { store.showSidebar || chrome.shown.contains(.left) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if store.document != nil { book } else { ShelfView(store: store, isDropTarget: isDropTarget) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PointerWatcher(chrome: chrome))
        .background(WindowChrome(store: store, showsButtons: store.document == nil || stripShown || boardShown))
        .ignoresSafeArea()
        .tint(store.cloth.mark)
        .navigationTitle(store.document == nil ? "Leaf" : store.documentTitle)
        .onDrop(of: [UTType.fileURL], isTargeted: $isDropTarget) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in store.open(url: url) }
            }
            return true
        }
        .onAppear { documentDidChange() }
        .onChange(of: store.document) { _, _ in documentDidChange() }
        .onChange(of: store.activeDrawingTool) { _, tool in chrome.isDrawing = tool != nil }
        .onChange(of: searchFocused) { _, focused in chrome.hold(.field, focused || pageFieldFocused) }
        .onChange(of: pageFieldFocused) { _, focused in chrome.hold(.field, focused || searchFocused) }
        .onReceive(NotificationCenter.default.publisher(for: .leafShowSearch)) { _ in revealSearch() }
        .onReceive(NotificationCenter.default.publisher(for: .leafAddNote)) { _ in presentNote() }
        .onReceive(NotificationCenter.default.publisher(for: .leafAddTextBox)) { _ in addTextBox() }
        .onReceive(NotificationCenter.default.publisher(for: .leafExtractPages)) { _ in activeSheet = .extraction }
        .onChange(of: store.editingTextBox) { _, annotation in
            guard let annotation else { return }
            textBoxToEdit = annotation
            activeSheet = .textBox
        }
        .sheet(item: $activeSheet, onDismiss: sheetDidDismiss) { sheet in
            Group {
                switch sheet {
                case .note: noteSheet
                case .textBox:
                    TextBoxSheet(store: store, annotation: textBoxToEdit) { activeSheet = nil }
                case .extraction:
                    PageExtractionSheet(pageCount: store.pageCount, currentPageIndex: store.currentPageIndex) { indices in
                        pendingExtraction = indices
                        activeSheet = nil
                    } onCancel: { activeSheet = nil }
                }
            }
            .tint(store.cloth.mark)
        }
        .alert("Leaf couldn’t finish that", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "Try opening the document again.") }
    }

    /// The page, and the cover that closes over it when an edge is reached.
    private var book: some View {
        ZStack(alignment: .topLeading) {
            PDFCanvas(store: store)
                .overlay { SelectionActions(store: store, addNote: presentNote) }
                .padding(.top, stripPinned ? LeafStyle.stripHeight : 0)
                .padding(.leading, store.showSidebar ? LeafStyle.boardWidth : 0)

            ForeEdge(store: store, isShown: chrome.shown.contains(.right))
                .padding(.top, stripShown ? LeafStyle.stripHeight : 0)

            if boardShown {
                CoverBoard(store: store, tab: $boardTab, searchFocused: $searchFocused)
                    .frame(width: LeafStyle.boardWidth)
                    .transition(reduceMotion ? .opacity : .coverSwing)
            }
            if stripShown || boardShown {
                TopStrip(store: store, chrome: chrome, pageFieldFocused: $pageFieldFocused,
                         isPinned: stripPinned,
                         find: revealSearch, addTextBox: addTextBox, extract: { activeSheet = .extraction })
                    .transition(reduceMotion ? .opacity : .move(edge: .top))
            }
            if store.isMarking || store.pendingTextBox != nil {
                MarkTray(store: store, addNote: presentNote, addTextBox: addTextBox)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
            if isDropTarget {
                Rectangle().strokeBorder(store.cloth.mark, lineWidth: 8).allowsHitTesting(false)
            }
        }
        .animation(.spring(duration: 0.38, bounce: 0), value: boardShown)
        .animation(.spring(duration: 0.24, bounce: 0), value: stripShown)
        .animation(.spring(duration: 0.28, bounce: 0.08), value: store.isMarking || store.pendingTextBox != nil)
    }

    private func documentDidChange() {
        chrome.dismissAll()
        store.showSidebar = false
        boardTab = (store.document?.outlineRoot?.numberOfChildren ?? 0) > 0 ? .contents : .pages
    }

    private var noteSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Note on page \(store.currentPageIndex + 1)")
                .font(LeafStyle.stamp(26))
            Text("It stays with the PDF when you save.")
                .foregroundStyle(.secondary)
            TextEditor(text: $noteText).font(.body)
                .padding(8).frame(height: 130)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.primary.opacity(0.15)))
                .accessibilityLabel("Note text")
            if let noteValidationMessage {
                Label(noteValidationMessage, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12)).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { activeSheet = nil; noteText = "" }.keyboardShortcut(.cancelAction)
                Button("Add Note") {
                    if store.addNote(text: noteText) {
                        noteText = ""
                        activeSheet = nil
                    } else {
                        noteValidationMessage = store.errorMessage ?? "This note couldn’t be added."
                        store.errorMessage = nil
                    }
                }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(26).frame(width: 430)
    }

    private func presentNote() {
        guard store.document != nil else { return }
        noteValidationMessage = nil
        activeSheet = .note
    }

    private func addTextBox() {
        guard store.document != nil else { return }
        store.activeDrawingTool = nil
        store.cancelTextPlacement()
        store.editingTextBox = nil
        textBoxToEdit = nil
        activeSheet = .textBox
    }

    private func sheetDidDismiss() {
        store.editingTextBox = nil
        textBoxToEdit = nil
        guard let indices = pendingExtraction else { return }
        pendingExtraction = nil
        DispatchQueue.main.async {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.pdf]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = "\(store.documentTitle) — extracted pages.pdf"
            panel.prompt = "Save Pages"
            if panel.runModal() == .OK, let url = panel.url {
                store.extractPages(indices, to: url)
            }
        }
    }

    private func revealSearch() {
        guard store.document != nil else { return }
        boardTab = .find
        chrome.reveal(.left)
        // The field exists only once the board has swung in.
        DispatchQueue.main.async { searchFocused = true }
    }
}
