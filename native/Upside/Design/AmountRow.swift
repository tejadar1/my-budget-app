import SwiftUI

/// A name with its amount at the end of the line, the way list rows read at
/// normal sizes. At the accessibility Text Sizes there isn't room for both,
/// so the amount moves under the name, whole, as Apple's own lists do,
/// instead of breaking into pieces ("$38." / "36").
struct AmountRow<Name: View, Amount: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    var alignment: VerticalAlignment = .firstTextBaseline
    @ViewBuilder var name: Name
    @ViewBuilder var amount: Amount

    var body: some View {
        if size.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                name
                amount.lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment) {
                name
                Spacer(minLength: 8)
                amount.lineLimit(1)
            }
        }
    }
}
