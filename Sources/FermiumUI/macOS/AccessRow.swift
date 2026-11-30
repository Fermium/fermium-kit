#if os(macOS)
import SwiftUI

public enum Access: Sendable, Equatable {
    case granted, denied, notAsked
}

public struct AccessRow: View {
    let symbol: String
    let title: String
    let text: String
    let access: Access
    let button: String
    let action: () -> Void

    public init(symbol: String, title: String, text: String, access: Access, button: String = "Allow", action: @escaping () -> Void) {
        self.symbol = symbol
        self.title = title
        self.text = text
        self.access = access
        self.button = button
        self.action = action
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if access == .granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            } else {
                Button(access == .denied ? "Open Settings" : button, action: action)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .animation(.easeOut(duration: 0.2), value: access)
    }
}
#endif
