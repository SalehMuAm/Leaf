import SwiftUI

/// Something that waits outside the window and slides in over the page.
///
/// It stays built while it is away. Making it on arrival costs the first frames of
/// the movement, and removing it on departure loses the movement altogether. The
/// springs also let it turn round halfway when the pointer changes its mind.
struct Drawer<Content: View>: View {
    let edge: Edge
    let isOpen: Bool
    /// How far it travels: its own size, plus the reach of its shadow.
    let travel: CGFloat
    @ViewBuilder let content: Content

    @State private var progress: CGFloat = 0
    @State private var isAway = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static var arrival: Animation { .smooth(duration: 0.34) }
    static var departure: Animation { .smooth(duration: 0.30) }

    var body: some View {
        content
            .disabled(isAway && !isOpen)
            .offset(reduceMotion ? .zero : offset)
            .opacity(reduceMotion ? progress : (isAway && !isOpen ? 0 : 1))
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
            .onAppear { if isOpen { progress = 1; isAway = false } }
            .onChange(of: isOpen) { _, open in
                if open { isAway = false }
                withAnimation(open ? Self.arrival : Self.departure, completionCriteria: .logicallyComplete) {
                    progress = open ? 1 : 0
                } completion: {
                    if !isOpen { isAway = true }
                }
            }
    }

    private var offset: CGSize {
        let distance = travel * (1 - progress)
        switch edge {
        case .top: return CGSize(width: 0, height: -distance)
        case .bottom: return CGSize(width: 0, height: distance)
        case .leading: return CGSize(width: -distance, height: 0)
        case .trailing: return CGSize(width: distance, height: 0)
        }
    }
}
