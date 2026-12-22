import SwiftUI

/// What Leaf shows with no file open: the books you had down recently.
struct ShelfView: View {
    @ObservedObject var store: DocumentStore
    let isDropTarget: Bool
    @State private var hovered: Book?
    @Environment(\.colorScheme) private var colorScheme

    struct Book: Identifiable, Equatable {
        let title: String
        let url: URL?
        let pages: Int?
        let cloth: Cloth
        var id: String { url?.path ?? "welcome" }

        /// Thickness follows the page count, gently: a 600-page book is wide, not a wall.
        var thickness: CGFloat {
            guard let pages else { return 44 }
            return min(92, 24 + 3.1 * CGFloat(pages).squareRoot())
        }
        /// Trim sizes vary on a real shelf. Fixed per title.
        var trim: CGFloat { 0.74 + CGFloat(Cloth.stableHash("trim" + title) % 27) / 100 }
    }

    private var isDark: Bool { colorScheme == .dark }
    private var ground: Color { isDark ? LeafStyle.ink : LeafStyle.marigold }
    private var ink: Color { isDark ? LeafStyle.marigold : LeafStyle.ink }

    private var recent: [Book] {
        store.recentURLs.map { url in
            let title = url.deletingPathExtension().lastPathComponent
            return Book(title: title.spineTitle, url: url, pages: store.shelfPageCounts[url.path], cloth: .binding(for: title))
        }
    }
    private let guide = Book(title: "Welcome to Leaf", url: nil, pages: 5, cloth: DocumentStore.welcomeCloth)

    var body: some View {
        GeometryReader { geometry in
            let shelfHeight = max(180, geometry.size.height * 0.54)
            ZStack(alignment: .topLeading) {
                WindowDragArea()
                VStack(alignment: .leading, spacing: 20) {
                    let size = min(76, geometry.size.width / 11.5)
                    // One text per line: SwiftUI will not set leading tighter than the face's own.
                    VStack(alignment: .leading, spacing: -size * 0.32) {
                        ForEach(headline, id: \.self) { Text($0).font(LeafStyle.stamp(size)).tracking(-0.4).fixedSize() }
                    }
                    .accessibilityElement(children: .combine)
                    .allowsHitTesting(false)
                    HStack(spacing: 14) {
                        Button(action: store.openPanel) {
                            Text("Open a PDF").font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ground).padding(.horizontal, 16).frame(height: 36)
                                .background(ink, in: RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).keyboardShortcut(.defaultAction)
                        Text(hovered.map(detail) ?? "⌘O")
                            .font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    }
                }
                .foregroundStyle(ink)
                .padding(.top, 48).padding(.horizontal, 40)

                shelf(height: shelfHeight, width: geometry.size.width - 80)
                    .padding(.leading, 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .background(ground)
        .animation(.spring(duration: 0.3, bounce: 0.15), value: hovered)
        .animation(.spring(duration: 0.3, bounce: 0), value: isDropTarget)
    }

    private var headline: [String] {
        if isDropTarget { return ["Let go."] }
        return recent.isEmpty ? ["Drop a PDF here."] : ["Pull one down,", "or drop a PDF here."]
    }

    private func detail(_ book: Book) -> String {
        guard let url = book.url else { return "Five pages on how Leaf works" }
        let folder = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        guard let pages = book.pages else { return folder }
        return "\(pages) \(pages == 1 ? "page" : "pages"), \(folder)"
    }

    private func shelf(height: CGFloat, width: CGFloat) -> some View {
        // Leave room for the guide, which leans against whatever is standing.
        let reserve = guide.thickness + height * 0.16
        var room = width - reserve
        let standing = Array(recent.prefix { room -= $0.thickness + 2; return room >= 0 })
        // A few books are drawn larger so the shelf carries the window.
        let total = standing.reduce(CGFloat(0)) { $0 + $1.thickness + 2 }
        let scale = min(1.7, max(1, (width - reserve) / max(1, total)))
        let angle = 7.0
        // Lean until the guide rests on its neighbour's top corner.
        let lean = min(height * guide.trim, (standing.last?.trim ?? 0) * height) * tan(angle * .pi / 180)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(standing) { book in spine(book, height: height, scale: scale) }
            spine(guide, height: height, scale: standing.isEmpty ? 1.7 : scale)
                .rotationEffect(.degrees(standing.isEmpty ? 0 : -angle), anchor: .bottomLeading)
                .padding(.leading, lean)
        }
    }

    private func spine(_ book: Book, height: CGFloat, scale: CGFloat) -> some View {
        let length = (height * book.trim).rounded()
        return Button {
            if let url = book.url { store.open(url: url) }
            else if let url = LeafResources.welcomeURL { store.openWelcomeDocument(url: url) }
        } label: {
            Spine(title: book.title, cloth: book.cloth, thickness: (book.thickness * scale).rounded(), length: length)
                // Extra cloth below the shelf line, so a lifted book never shows a gap.
                .padding(.bottom, -24)
                .offset(y: hovered == book ? -16 : 0)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = book } else if hovered == book { hovered = nil }
        }
        .help(book.url?.path ?? book.title)
        .accessibilityLabel("Open \(book.title)")
    }
}

struct Spine: View {
    let title: String
    let cloth: Cloth
    let thickness: CGFloat
    let length: CGFloat

    var body: some View {
        ClothSurface(cloth: cloth)
            .frame(width: thickness, height: length + 24)
            // A spine is slightly round: light on one shoulder, shade on the other.
            .overlay {
                LinearGradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .clear, location: 0.22),
                                       .init(color: .clear, location: 0.70), .init(color: .black.opacity(0.24), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .overlay(alignment: .top) {
                Text(title)
                    .font(LeafStyle.stamp(min(46, max(14, thickness * 0.58)))).lineLimit(thickness > 60 ? 2 : 1).lineSpacing(-6).minimumScaleFactor(0.5)
                    .foregroundStyle(cloth.ink)
                    .frame(width: length - 40, height: thickness, alignment: .leading)
                    .rotationEffect(.degrees(90))
                    .frame(width: thickness, height: length - 40)
                    .padding(.top, 20)
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
            .contentShape(Rectangle())
    }
}
