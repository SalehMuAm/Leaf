import SwiftUI

/// The pencil tray at the foot of the page. It exists only while you are marking.
struct MarkTray: View {
    @ObservedObject var store: DocumentStore
    let addNote: () -> Void
    let addTextBox: () -> Void

    private static let inks: [(name: String, hex: UInt32)] = [
        ("Red", 0xD7301F), ("Blue", 0x1F55C4), ("Green", 0x1B7F4B), ("Black", 0x1D1609)
    ]
    private var cloth: Cloth { store.cloth }

    var body: some View {
        Group {
            if store.pendingTextBox != nil {
                HStack(spacing: 14) {
                    Text("Click the page to place your text")
                    Button("Cancel") { store.cancelTextPlacement() }
                        .buttonStyle(StampedButtonStyle(cloth: cloth, width: nil)).help("Cancel (Esc)")
                }
                .padding(.leading, 8)
            } else {
                tools
            }
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(cloth.ink)
        .padding(8)
        .background(ClothSurface(cloth: cloth))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.36), radius: 16, y: 7)
        .fixedSize()
    }

    private var tools: some View {
        HStack(spacing: 2) {
            Button(action: store.highlightSelection) { Image(systemName: "highlighter") }
                .buttonStyle(StampedButtonStyle(cloth: cloth)).disabled(!store.selectionAvailable)
                .help("Highlight selected text (⇧⌘H)").accessibilityLabel("Highlight selected text")
            Button(action: addNote) { Image(systemName: "note.text") }
                .buttonStyle(StampedButtonStyle(cloth: cloth)).help("Add a note (⇧⌘N)").accessibilityLabel("Add note")
            Button(action: addTextBox) { Image(systemName: "textbox") }
                .buttonStyle(StampedButtonStyle(cloth: cloth)).help("Add a text box (⇧⌘T)").accessibilityLabel("Add text box")
            seam
            ForEach(DrawingTool.allCases) { tool in
                Button {
                    // A second click puts the tool down and gives text selection back.
                    if store.activeDrawingTool == tool { store.activeDrawingTool = nil } else { store.beginDrawing(tool: tool) }
                } label: { Image(systemName: tool.systemImage) }
                .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.activeDrawingTool == tool))
                .help(tool.title).accessibilityLabel(tool.title)
                .accessibilityAddTraits(store.activeDrawingTool == tool ? .isSelected : [])
            }
            seam
            ForEach(Self.inks, id: \.hex) { ink in
                let color = NSColor(leafHex: ink.hex)
                Button { store.drawingColor = color } label: {
                    Circle().fill(Color(nsColor: color)).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(cloth.ink.opacity(0.7), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().strokeBorder(cloth.ink, lineWidth: store.drawingColor == color ? 2 : 0))
                        .frame(width: 24, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(ink.name).accessibilityLabel("\(ink.name) ink")
                .accessibilityAddTraits(store.drawingColor == color ? .isSelected : [])
            }
            Menu {
                Picker("Width", selection: $store.drawingLineWidth) {
                    ForEach([1, 2, 3, 5, 8], id: \.self) { Text("\($0) pt").tag(CGFloat($0)) }
                }.pickerStyle(.inline)
                Divider()
                Button("Other Color…") { InkPanel.shared.show(for: store) }
            } label: { Text("\(Int(store.drawingLineWidth)) pt").monospacedDigit() }
            .menuStyle(.button).menuIndicator(.hidden)
            .buttonStyle(StampedButtonStyle(cloth: cloth, width: 38)).fixedSize()
            .help("Line width and other colors").accessibilityLabel("Line width, \(Int(store.drawingLineWidth)) points")
            seam
            Button("Done") { store.endDrawing() }
                .buttonStyle(StampedButtonStyle(cloth: cloth, width: nil)).help("Put the tools away (Esc)")
        }
    }

    private var seam: some View {
        Rectangle().fill(cloth.ink.opacity(0.28)).frame(width: 1, height: 18).padding(.horizontal, 6)
    }
}

/// The system colour panel, for an ink the tray does not carry.
@MainActor
private final class InkPanel: NSObject {
    static let shared = InkPanel()
    private weak var store: DocumentStore?

    func show(for store: DocumentStore) {
        self.store = store
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = store.drawingColor
        panel.setTarget(self)
        panel.setAction(#selector(pick(_:)))
        panel.orderFront(nil)
    }

    @objc private func pick(_ panel: NSColorPanel) { store?.drawingColor = panel.color }
}

/// What you can do with the words you just selected, beside those words.
struct SelectionActions: View {
    @ObservedObject var store: DocumentStore
    let addNote: () -> Void
    private let size = CGSize(width: 206, height: 36)

    var body: some View {
        GeometryReader { geometry in
            if let anchor = store.selectionAnchor {
                HStack(spacing: 2) {
                    Button("Highlight") { store.highlightSelection(); store.selectionAnchor = nil }
                        .help("Highlight (⇧⌘H)")
                    Button("Note") { addNote(); store.selectionAnchor = nil }.help("Add a note here (⇧⌘N)")
                    Button("Copy") { store.pdfView?.copy(nil); store.selectionAnchor = nil }.help("Copy (⌘C)")
                }
                .buttonStyle(StampedButtonStyle(cloth: store.cloth, width: nil))
                .padding(4)
                .background(ClothSurface(cloth: store.cloth))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
                .fixedSize()
                .position(Self.position(for: anchor, size: size, in: geometry.size))
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: store.selectionAnchor)
    }

    /// Above the selection, below it when there is no room, inside the page always.
    static func position(for anchor: CGRect, size: CGSize, in bounds: CGSize) -> CGPoint {
        let half = size.width / 2 + 8
        let x = bounds.width > half * 2 ? min(max(anchor.midX, half), bounds.width - half) : bounds.width / 2
        let above = anchor.minY - size.height / 2 - 8
        // The strip answers to the top of the window, so stay clear of it.
        let y = above > LeafStyle.stripHeight + size.height / 2 ? above : anchor.maxY + size.height / 2 + 8
        return CGPoint(x: x, y: min(y, bounds.height - size.height / 2 - 8))
    }
}
