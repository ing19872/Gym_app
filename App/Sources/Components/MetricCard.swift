import SwiftUI

/// Compact metric tile using Dynamic Type, `.monospacedDigit()`, semantic system surfaces,
/// and 8pt-grid spacing (`12pt` padding, `12pt` concentric corner radius).
public struct MetricCard: View {
    public let title: String
    public let value: String
    public let alignment: HorizontalAlignment
    public let prominent: Bool

    public init(
        title: String,
        value: String,
        alignment: HorizontalAlignment = .leading,
        prominent: Bool = true
    ) {
        self.title = title
        self.value = value
        self.alignment = alignment
        self.prominent = prominent
    }

    public var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font((prominent ? Font.title3 : Font.subheadline).monospacedDigit().weight(prominent ? .bold : .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: frameAlignment)
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private var frameAlignment: Alignment {
        switch alignment {
        case .center: .center
        case .trailing: .trailing
        default: .leading
        }
    }
}

#Preview("Light Mode") {
    HStack(spacing: 8) {
        MetricCard(title: "Est. 1RM", value: "142.5 kg")
        MetricCard(title: "Mean Vel", value: "0.78 m/s", alignment: .center, prominent: false)
    }
    .padding()
}

#Preview("Dark Mode") {
    HStack(spacing: 8) {
        MetricCard(title: "Est. 1RM", value: "142.5 kg")
        MetricCard(title: "Mean Vel", value: "0.78 m/s", alignment: .center, prominent: false)
    }
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type") {
    MetricCard(title: "Heaviest Load", value: "225.0 lb")
        .padding()
        .dynamicTypeSize(.accessibility2)
}
