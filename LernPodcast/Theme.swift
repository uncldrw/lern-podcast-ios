import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(uiColor: .systemBackground)
    static let surface = Color(uiColor: .secondarySystemFill)
    static let ink = Color(uiColor: .label)
    static let muted = Color(uiColor: .secondaryLabel)
    static let line = Color(uiColor: .systemFill)
    static let accent = dynamic(light: 0xE0561A, dark: 0xFF8A4C)
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x000000)
    static let danger = dynamic(light: 0xC0281F, dark: 0xFF7A70)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

func formatTime(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.isFinite ? seconds.rounded() : 0))
    return String(format: "%d:%02d", s / 60, s % 60)
}

func formatRate(_ rate: Float) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "de_DE")
    f.minimumFractionDigits = rate == rate.rounded() ? 1 : 2
    f.maximumFractionDigits = 2
    return (f.string(from: NSNumber(value: rate)) ?? "\(rate)") + "×"
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
