import SwiftUI
import UIKit

extension AnyTransition {
    /// Slides in from `edge` with a fade, or only fades when the person has
    /// turned on Reduce Motion (Settings › Accessibility › Motion), the way
    /// Apple's own apps swap movement for a dissolve.
    static func slide(from edge: Edge) -> AnyTransition {
        UIAccessibility.isReduceMotionEnabled ? .opacity : .move(edge: edge).combined(with: .opacity)
    }
}

/// One line for names and labels, the way they look at normal sizes, but
/// wrapping onto more lines at the accessibility Text Sizes instead of being
/// cut off, as Apple's own lists do.
private struct OneLineUnlessLarge: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    let large: Int
    func body(content: Content) -> some View {
        content.lineLimit(size.isAccessibilitySize ? large : 1)
    }
}

extension View {
    func oneLine(orAtLargeSizes lines: Int = 3) -> some View {
        modifier(OneLineUnlessLarge(large: lines))
    }
}
