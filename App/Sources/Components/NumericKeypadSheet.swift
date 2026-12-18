import SwiftUI

public struct NumericKeypadSheet: View {
    @Environment(\.dismiss) private var dismiss

    public let title: String
    public let subtitle: String?
    public let allowsDecimal: Bool
    public let initialValue: Double?
    public let quickStep: Double?
    public let unitSuffix: String?
    public let onApply: (Double?) -> Void

    @State private var inputText: String

    public init(
        title: String,
        subtitle: String? = nil,
        allowsDecimal: Bool = true,
        initialValue: Double? = nil,
        quickStep: Double? = nil,
        unitSuffix: String? = nil,
        onApply: @escaping (Double?) -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.allowsDecimal = allowsDecimal
        self.initialValue = initialValue
        self.quickStep = quickStep
        self.unitSuffix = unitSuffix
        self.onApply = onApply
        if let initialValue {
            self._inputText = State(initialValue: Self.formatNumeric(initialValue))
        } else {
            self._inputText = State(initialValue: "")
        }
    }

    public var body: some View {
        VStack(spacing: Theme.Spacing.lg) {
            headerBar
            readoutDisplay

            if let quickStep {
                quickStepBar(step: quickStep)
            }

            keypadGrid

            Button {
                let parsed = inputText.isEmpty ? nil : Double(inputText)
                onApply(parsed)
                dismiss()
            } label: {
                Text("Done")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.Colors.voltGradient, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
            .buttonStyle(.plain)
        }
        .padding(Theme.Spacing.lg)
        .frame(maxWidth: Theme.Layout.readableMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.Colors.surfaceBase)
        .preferredColorScheme(.dark)
        .presentationDetents([.height(490), .medium])
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button("Clear") {
                inputText = ""
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Theme.Spacing.md)
            .frame(minHeight: 36)
            .background(Theme.Colors.surfaceElevated, in: Capsule())
            .buttonStyle(.plain)
        }
    }

    private var readoutDisplay: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
            Text(inputText.isEmpty ? "—" : inputText)
                .font(.largeTitle.monospacedDigit().weight(.bold))
                .fontDesign(.rounded)
                .foregroundStyle(inputText.isEmpty ? .tertiary : .primary)
                .contentTransition(.numericText())

            if let unitSuffix, !unitSuffix.isEmpty, !inputText.isEmpty {
                Text(unitSuffix)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 68)
        .padding(.horizontal, Theme.Spacing.lg)
        .glassCard(cornerRadius: 14)
    }

    private func quickStepBar(step: Double) -> some View {
        let stepText = Self.formatNumeric(step)
        return HStack(spacing: Theme.Spacing.sm) {
            Button {
                adjust(by: -step)
            } label: {
                Text("-\(stepText)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .fontDesign(.rounded)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(Theme.Colors.surfaceElevated, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                adjust(by: step)
            } label: {
                Text("+\(stepText)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .fontDesign(.rounded)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(Theme.Colors.surfaceElevated, in: Capsule())
            }
            .buttonStyle(.plain)

            if let initialValue {
                Button {
                    inputText = Self.formatNumeric(initialValue)
                } label: {
                    Text("Reset")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.Colors.volt)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Theme.Colors.voltTint, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var keypadGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.sm), count: 3)

        return LazyVGrid(columns: columns, spacing: Theme.Spacing.sm) {
            ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9"], id: \.self) { digit in
                digitKey(digit)
            }

            if allowsDecimal {
                digitKey(".")
            } else {
                Color.clear
                    .frame(height: 52)
            }

            digitKey("0")

            Button {
                if !inputText.isEmpty {
                    inputText.removeLast()
                }
            } label: {
                Image(systemName: "delete.left.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Backspace")
        }
    }

    private func digitKey(_ symbol: String) -> some View {
        Button {
            appendSymbol(symbol)
        } label: {
            Text(symbol)
                .font(.title2.monospacedDigit().weight(.semibold))
                .fontDesign(.rounded)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
        }
        .buttonStyle(.plain)
    }

    private func appendSymbol(_ symbol: String) {
        if symbol == "." {
            guard allowsDecimal, !inputText.contains(".") else { return }
            inputText = inputText.isEmpty ? "0." : inputText + "."
            return
        }
        if inputText == "0" {
            inputText = symbol
        } else if inputText.count < 8 {
            inputText.append(symbol)
        }
    }

    private func adjust(by delta: Double) {
        let current = Double(inputText) ?? 0
        let updated = max(0, current + delta)
        inputText = updated == 0 ? "" : Self.formatNumeric(updated)
    }

    private static func formatNumeric(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

#Preview("Weight Keypad — Dark Mode") {
    NumericKeypadSheet(
        title: "Weight",
        subtitle: "Barbell Back Squat · Set 1",
        allowsDecimal: true,
        initialValue: 135,
        quickStep: 5,
        unitSuffix: "lb",
        onApply: { _ in }
    )
}

#Preview("Reps Keypad — Dark Mode") {
    NumericKeypadSheet(
        title: "Reps",
        subtitle: "Machine Chest-Supported Row · Set 2",
        allowsDecimal: false,
        initialValue: 10,
        quickStep: 1,
        unitSuffix: "reps",
        onApply: { _ in }
    )
}
