import SwiftUI
import UIKit

extension Color {
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    static let brand = dynamic(0x8256E8, 0x8256E8)
    static let brandText = dynamic(0x6236CC, 0xB79CFA)
    static let ground = dynamic(0xF6F4FB, 0x100E16)
    static let card = dynamic(0xFFFFFF, 0x1E1A2B)
    static let ink = dynamic(0x17151F, 0xF4F1FB)
    static let muted = dynamic(0x625D70, 0xA9A2BC)
    static let hairline = dynamic(0xE7E2F2, 0x332D45)
    static let lavender = dynamic(0xECE5FD, 0x352A58)
    static let onLavender = dynamic(0x5A30C0, 0xD3C3FF)
    static let hero = dynamic(0x1E1A2B, 0x261F3D)
    static let heroButton = dynamic(0x3A3350, 0x3A3350)
    static let waveOn = dynamic(0x8256E8, 0xA98BF5)
    static let waveOff = dynamic(0xCFC7E0, 0x4A4260)
    static let danger = dynamic(0xB3261E, 0xFF9C92)
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fill = Color.brand
    var height: CGFloat = 56
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(fill, in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension View {
    func card(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: radius))
    }

    /// Shared page look: background and a scrolling column.
    func screen() -> some View {
        self.foregroundStyle(Color.ink).background(Color.ground.ignoresSafeArea())
    }

    func problemAlert(_ problem: Binding<AudoraError?>) -> some View {
        alert(problem.wrappedValue?.title ?? "", isPresented: Binding(
            get: { problem.wrappedValue != nil }, set: { if !$0 { problem.wrappedValue = nil } })
        ) { Button("OK", role: .cancel) {} } message: { Text(problem.wrappedValue?.errorDescription ?? "") }
    }

    /// The main button of a screen, always reachable at the bottom.
    func bottomAction<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        safeAreaInset(edge: .bottom) {
            content()
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.ground.opacity(0.94).ignoresSafeArea())
        }
    }
}
