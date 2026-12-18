import SwiftUI

public enum StatusBadgeTone: Sendable {
    case accent
    case positive
    case warning
    case neutral

    var tint: Color {
        switch self {
        case .accent: .accentColor
        case .positive: .green
        case .warning: .orange
        case .neutral: .secondary
        }
    }
}

/// Compact semantic capsule badge using SF Symbols, `4pt` icon-to-label spacing, and optional
/// SwiftUI material backing for camera HUD overlays.
public struct StatusBadge: View {
    public let title: String
    public let systemImage: String?
    public let tone: StatusBadgeTone
    public let useMaterial: Bool

    public init(
        title: String,
        systemImage: String? = nil,
        tone: StatusBadgeTone = .accent,
        useMaterial: Bool = false
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.useMaterial = useMaterial
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tone.tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            if useMaterial {
                Capsule().fill(.ultraThinMaterial)
            } else {
                Capsule().fill(tone.tint.opacity(0.14))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light Mode") {
    HStack(spacing: 8) {
        StatusBadge(title: "Superset", tone: .accent)
        StatusBadge(title: "+0.09 m/s Cycle 1 -> 2", systemImage: "arrow.up.right", tone: .positive)
        StatusBadge(title: "Level ✓", systemImage: "level", tone: .positive, useMaterial: true)
    }
    .padding()
}

#Preview("Dark Mode") {
    HStack(spacing: 8) {
        StatusBadge(title: "LOCKED", systemImage: "circle.fill", tone: .positive, useMaterial: true)
        StatusBadge(title: "4.5°", systemImage: "exclamationmark.triangle", tone: .warning, useMaterial: true)
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    StatusBadge(title: "VBT Ready", systemImage: "video.badge.waveform", tone: .accent)
        .padding()
        .dynamicTypeSize(.accessibility2)
}
