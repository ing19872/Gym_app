import SwiftUI

public enum InlineBannerTone: Sendable {
    case warning
    case error
    case info

    var tint: Color {
        switch self {
        case .warning: .orange
        case .error: .red
        case .info: .accentColor
        }
    }
}

/// Non-destructive inline feedback banner with semantic tinting, high-contrast primary text,
/// `12pt` padding, concentric `12pt` radius, and an optional retry action.
public struct InlineBanner: View {
    public let message: String
    public let systemImage: String
    public let tone: InlineBannerTone
    public let retryTitle: String?
    public let onRetry: (() -> Void)?

    public init(
        message: String,
        systemImage: String,
        tone: InlineBannerTone = .warning,
        retryTitle: String? = nil,
        onRetry: (() -> Void)? = nil
    ) {
        self.message = message
        self.systemImage = systemImage
        self.tone = tone
        self.retryTitle = retryTitle
        self.onRetry = onRetry
    }

    public var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(tone.tint)
                .font(.body.weight(.semibold))

            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let retryTitle, let onRetry {
                Button(retryTitle, action: onRetry)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(tone.tint)
                    .frame(minHeight: 44)
            }
        }
        .padding(12)
        .background(tone.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light Mode") {
    VStack(spacing: 12) {
        InlineBanner(
            message: "Tripod movement detected mid-set. Review reps carefully.",
            systemImage: "exclamationmark.triangle.fill",
            tone: .warning
        )
        InlineBanner(
            message: "Skipped — Knee pain",
            systemImage: "forward.end.circle.fill",
            tone: .warning
        )
        InlineBanner(
            message: "Could not load workout history.",
            systemImage: "exclamationmark.circle.fill",
            tone: .error,
            retryTitle: "Retry",
            onRetry: {}
        )
    }
    .padding()
}

#Preview("Dark Mode") {
    InlineBanner(
        message: "Tripod movement detected mid-set. Review reps carefully.",
        systemImage: "exclamationmark.triangle.fill",
        tone: .warning
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    InlineBanner(
        message: "Skipped — Knee pain",
        systemImage: "forward.end.circle.fill",
        tone: .warning
    )
    .padding()
    .dynamicTypeSize(.accessibility2)
}
