import SwiftUI

public extension View {
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        if #available(macOS 26, iOS 26, *) {
            glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

public struct GlassButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .opacity(configuration.isPressed ? 0.7 : 1)
        if #available(macOS 26, iOS 26, *) {
            label.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            label.background(.regularMaterial, in: Capsule())
        }
    }
}

public extension ButtonStyle where Self == GlassButtonStyle {
    static var fermiumGlass: GlassButtonStyle { GlassButtonStyle() }
}
