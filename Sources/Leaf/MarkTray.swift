import SwiftUI

/// The tool tray at the foot of the page, there while you are marking.
struct MarkTray: View {
    @ObservedObject var store: DocumentStore
    let addNote: () -> Void
    let addTextBox: () -> Void

    private static let inks: [(name: String, hex: UInt32)] = [
        ("Red", 0xD7301F), ("Blue", 0x1F55C4), ("Green", 0x1B7F4B), ("Black", 0x1D1609)
    ]
    private var cloth: Cloth { store.cloth }
    @State private var asksForSelection = false

    var body: some View {
        VStack(spacing: 0) {
            if store.pendingTextBox != nil {
                HStack(spacing: 14) {
                    Text("Click the page to place your text")
                    Button("Cancel") { store.cancelTextPlacement() }
                        .buttonStyle(StampedButtonStyle(cloth: cloth, width: nil)).help("Cancel (Esc)")
                }
                .padding(.leading, 8)
            } else {
                if store.activeDrawingTool != nil {
                    inkRow
                    Rectangle().fill(cloth.ink.opacity(0.2)).frame(height: 1).padding(.top, 6).padding(.bottom, 7)
                } else if asksForSelection {
                    Text("Select some words on the page, then choose Highlight.").frame(height: 28)
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                    Rectangle().fill(cloth.ink.opacity(0.2)).frame(height: 1).padding(.top, 6).padding(.bottom, 7)
                }
                tools
            }
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(cloth.ink)
        .fixedSize()
        .padding(8)
        .background(ClothSurface(cloth: cloth))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .shadow(color: .black.opacity(0.36), radius: 16, y: 7)
        .animation(.smooth(duration: 0.2), value: store.activeDrawingTool == nil)
        .animation(.smooth(duration: 0.2), value: asksForSelection)
        .onChange(of: store.selectionAvailable) { _, available in if available { asksForSelection = false } }
        .onChange(of: store.isMarking) { _, _ in asksForSelection = false }
        .onChange(of: store.activeDrawingTool) { _, _ in asksForSelection = false }
    }

    /// Every tool carries its name. A row of bare pictures is a guessing game.
    private var tools: some View {
        HStack(spacing: 1) {
            Button {
                if store.selectionAvailable { store.highlightSelection() } else {
                    store.activeDrawingTool = nil
                    asksForSelection = true
                }
            } label: { ToolLabel(title: "Highlight", symbol: "highlighter") }
                .buttonStyle(ToolCellStyle(cloth: cloth)).help("Highlight selected text (⇧⌘H)")
            Button { asksForSelection = false; addTextBox() } label: { ToolLabel(title: "Text box", symbol: "character.textbox") }
                .buttonStyle(ToolCellStyle(cloth: cloth)).help("Add a text box (⇧⌘T)")
            Button { asksForSelection = false; addNote() } label: { ToolLabel(title: "Note", symbol: "note.text") }
                .buttonStyle(ToolCellStyle(cloth: cloth)).help("Add a note (⇧⌘N)")
            tallSeam
            ForEach(DrawingTool.allCases) { tool in
                Button {
                    // A second click puts the tool down and gives text selection back.
                    if store.activeDrawingTool == tool { store.activeDrawingTool = nil } else { store.beginDrawing(tool: tool) }
                } label: { ToolLabel(title: tool.title, symbol: tool.systemImage) }
                .buttonStyle(ToolCellStyle(cloth: cloth, isOn: store.activeDrawingTool == tool))
                .help(tool.title)
                .accessibilityAddTraits(store.activeDrawingTool == tool ? .isSelected : [])
            }
            tallSeam
            Button("Done") { store.endDrawing() }
                .buttonStyle(ToolCellStyle(cloth: cloth)).help("Put the tools away (Esc)")
        }
    }

    /// Colour and width belong to the pen and shapes, so they come with them.
    private var inkRow: some View {
        HStack(spacing: 2) {
            ForEach(Self.inks, id: \.hex) { ink in
                let color = NSColor(leafHex: ink.hex)
                Button { store.drawingColor = color } label: {
                    Circle().fill(Color(nsColor: color)).frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(cloth.ink.opacity(0.7), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().strokeBorder(cloth.ink, lineWidth: store.drawingColor == color ? 2 : 0))
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(ink.name).accessibilityLabel("\(ink.name) ink")
                .accessibilityAddTraits(store.drawingColor == color ? .isSelected : [])
            }
            Button("Other Color…") { InkPanel.shared.show(for: store) }
                .buttonStyle(StampedButtonStyle(cloth: cloth, width: nil))
            seam
            ForEach([1, 2, 3, 5, 8], id: \.self) { points in
                Button { store.drawingLineWidth = CGFloat(points) } label: {
                    Capsule().frame(width: 18, height: CGFloat(points))
                }
                .buttonStyle(StampedButtonStyle(cloth: cloth, isOn: store.drawingLineWidth == CGFloat(points), width: 30))
                .help("\(points) point line").accessibilityLabel("Line width, \(points) points")
                .accessibilityAddTraits(store.drawingLineWidth == CGFloat(points) ? .isSelected : [])
            }
        }
    }

    private var tallSeam: some View {
        Rectangle().fill(cloth.ink.opacity(0.28)).frame(width: 1, height: 32).padding(.horizontal, 5)
    }

    private var seam: some View {
        Rectangle().fill(cloth.ink.opacity(0.28)).frame(width: 1, height: 18).padding(.horizontal, 6)
    }
}

struct ToolLabel: View {
    let title: String
    let symbol: String
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(height: 19)
            Text(title).font(.system(size: 10, weight: .medium)).fixedSize()
        }
    }
}

struct ToolCellStyle: ButtonStyle {
    let cloth: Cloth
    var isOn = false

    func makeBody(configuration: Configuration) -> some View { Cell(configuration: configuration, cloth: cloth, isOn: isOn) }

    private struct Cell: View {
        let configuration: Configuration
        let cloth: Cloth
        let isOn: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .foregroundStyle(isOn ? cloth.color : cloth.ink)
                .padding(.horizontal, 4).frame(minWidth: 48).frame(height: 44)
                .background(isOn ? cloth.ink : cloth.ink.opacity(configuration.isPressed ? 0.26 : (hovering ? 0.14 : 0)),
                            in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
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
