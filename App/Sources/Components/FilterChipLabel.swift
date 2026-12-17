import SwiftUI

/// Capsule filter chip label aligned to the 8pt grid (`4pt` tight gap, `12pt` horizontal / `8pt`
/// vertical padding) with semantic active accent styling.
public struct FilterChipLabel: View {
    public let title: String
    public let systemImage: String?
    public let isActive: Bool
    public let showsChevron: Bool

    public init(
        title: String,
        systemImage: String? = nil,
        isActive: Bool,
        showsChevron: Bool = true
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isActive = isActive
        self.showsChevron = showsChevron
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isActive ? Color.accentColor : Color.secondary.opacity(0.14))
        .foregroundStyle(isActive ? .white : .primary)
        .clipShape(Capsule())
    }
}

#Preview("Light Mode") {
    HStack(spacing: 8) {
        FilterChipLabel(title: "VBT Ready", systemImage: "video.badge.waveform", isActive: true, showsChevron: false)
        FilterChipLabel(title: "Category", isActive: false)
        FilterChipLabel(title: "Barbell", isActive: true)
    }
    .padding()
}

#Preview("Dark Mode") {
    HStack(spacing: 8) {
        FilterChipLabel(title: "Category", isActive: false)
        FilterChipLabel(title: "Barbell", isActive: true)
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    FilterChipLabel(title: "Equipment", isActive: true)
        .padding()
        .dynamicTypeSize(.accessibility2)
}
