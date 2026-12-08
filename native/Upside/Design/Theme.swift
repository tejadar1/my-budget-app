import SwiftUI
import UIKit

/// Light taps that confirm a choice, the way system apps do.
enum Haptics {
    /// A decision took effect (paid for overspending, saved a plan).
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    /// A small change (hid a row, changed the sort, moved a purchase).
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

/// Upside's look: Apple system styles plus a money-green accent.
enum Theme {
    /// Brand green, tuned for light and dark mode.
    /// Every color text is drawn in, as (light, dark) hex, so tests can check
    /// each one reads at Apple's 4.5:1 contrast for text.
    static let accentHex: (light: UInt32, dark: UInt32) = (0x157A3A, 0x4ADE80)
    static let warningHex: (light: UInt32, dark: UInt32) = (0xB45309, 0xFBBF24)
    static let overHex: (light: UInt32, dark: UInt32) = (0xC81E1E, 0xFF6961)
    static let accent = Color(light: accentHex.light, dark: accentHex.dark)
    /// Ring slices, biggest first; "Everything else" is always gray.
    static let sliceColors: [Color] = [accent, .blue, .orange, .purple, .teal, .pink]
    static let restSlice = Color.gray.opacity(0.5)
    static let warning = Color(light: warningHex.light, dark: warningHex.dark)
    static let over = Color(light: overHex.light, dark: overHex.dark)

    /// The summary card's gradient (same in both modes, white text on top).
    static let heroHex: [UInt32] = [0x166534, 0x0E5A2B, 0x052E16]
    static let heroGradient = LinearGradient(
        colors: heroHex.map { Color(hex: $0) },
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let iconGradient = LinearGradient(
        colors: [Color(hex: 0x6EE7A0), Color(hex: 0x0F7A3C)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Card colors, each dark enough for white text at 85% (Balance, Owed).
    static let cardHex: [(UInt32, UInt32)] = [
        (0x1D4ED8, 0x1E3A8A), (0xB91C1C, 0x7F1D1D), (0x7E22CE, 0x3B0764),
        (0x166534, 0x052E16), (0x854D0E, 0x422006), (0x115E59, 0x042F2E),
        (0x9D174D, 0x500724), (0x334155, 0x0F172A),
    ]
    static let cardGradients: [LinearGradient] = cardHex.map {
        LinearGradient(colors: [Color(hex: $0.0), Color(hex: $0.1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func cardGradient(for key: String) -> LinearGradient {
        var hash: UInt64 = 5381
        for byte in key.utf8 { hash = (hash &* 33) &+ UInt64(byte) }
        return cardGradients[Int(hash % UInt64(cardGradients.count))]
    }
}

extension Owner {
    var color: Color {
        switch self {
        case .p1: return Color(hex: 0x0A84FF)
        case .p2: return Color(hex: 0xFF9F0A)
        case .shared: return Color(hex: 0x8E8E93)
        case .unassigned: return Color(hex: 0xC7C7CC)
        }
    }

    var ink: Color {
        switch self {
        case .p2, .unassigned: return Color(hex: 0x1A1100)
        default: return .white
        }
    }
}

// MARK: - Money

enum Money {
    private static let whole: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()

    private static let exactFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        return f
    }()

    /// "$1,240" — for cards and summaries.
    static func short(_ cents: Cents) -> String {
        whole.string(from: NSNumber(value: Double(abs(cents)) / 100)) ?? "$0"
    }

    /// "-$12.34" — for transactions and balances.
    static func exact(_ cents: Cents) -> String {
        exactFormatter.string(from: NSNumber(value: Double(cents) / 100)) ?? "$0.00"
    }

    /// Like Apple Card: spending without a minus, money in with a plus.
    static func signed(_ cents: Cents) -> String {
        cents > 0 ? "+" + exact(cents) : exact(-cents)
    }
}

// MARK: - Colors from hex

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
