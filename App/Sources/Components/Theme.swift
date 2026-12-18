import SwiftUI

/// Centralised multiplatform design tokens derived from `DESIGN.md` (AMOLED + Glass + Gradient).
public enum Theme: Sendable {
    // MARK: - Surface & Semantic Colours

    public enum Colors: Sendable {
        /// True AMOLED black canvas background (`#000000`).
        public static let surfaceBase = Color.black
        /// Deep translucent obsidian glass card container (`#0D0F14` at 92% opacity, `18 pt` radius).
        public static let surfaceCard = Color(red: 0.051, green: 0.059, blue: 0.078).opacity(0.92)
        /// Crisp lifted glass input wells, chips, and floating controls (`#181C24`, `10–12 pt` radius).
        public static let surfaceElevated = Color(red: 0.094, green: 0.110, blue: 0.141)

        /// Subtle hairline separator (`0.5 pt`) for AMOLED glass card separation.
        public static let hairline = Color.white.opacity(0.08)

        /// Whisper-thin top-to-bottom glass rim stroke (`14%` fading to `2%` white).
        public static let glassRim = LinearGradient(
            colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )

        /// Subtle ambient glow for root screen headers.
        public static let ambientGlow = LinearGradient(
            colors: [Color.accentColor.opacity(0.11), Color.clear],
            startPoint: .top,
            endPoint: .bottom
        )

        /// Refined primary CTA gradient.
        public static let accentGradient = LinearGradient(
            colors: [
                Color(red: 0.22, green: 0.56, blue: 1.0),
                Color(red: 0.12, green: 0.38, blue: 0.92)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Refined completion / PR gradient.
        public static let optimalGradient = LinearGradient(
            colors: [
                Color(red: 0.20, green: 0.85, blue: 0.48),
                Color(red: 0.10, green: 0.68, blue: 0.38)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        /// Single primary brand tint for active tabs, links, and primary CTAs.
        public static let accent = Color.accentColor

        /// Optimal / Complete / PR status colour.
        public static let optimal = Color.green
        /// Moderate / In Progress status colour.
        public static let moderate = Color.orange
        /// Strain / High Intensity / Alert status colour.
        public static let strain = Color.red
        /// Recovery / Sleep / Calm status colour.
        public static let recovery = Color.indigo

        public static let optimalTint = Color.green.opacity(0.16)
        public static let moderateTint = Color.orange.opacity(0.14)
        public static let strainTint = Color.red.opacity(0.14)
        public static let recoveryTint = Color.indigo.opacity(0.14)
        public static let accentTint = Color.accentColor.opacity(0.14)

        // MARK: - Pop Palette (Ladder + AMOLED Glass)

        public static let volt = Color(red: 0.847, green: 1.0, blue: 0.247)
        public static let voltTint = Color(red: 0.847, green: 1.0, blue: 0.247).opacity(0.16)
        public static let voltGradient = LinearGradient(
            colors: [
                Color(red: 0.88, green: 1.0, blue: 0.34),
                Color(red: 0.72, green: 0.94, blue: 0.16)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        public static let coral = Color(red: 1.0, green: 0.36, blue: 0.34)
        public static let coralTint = Color(red: 1.0, green: 0.36, blue: 0.34).opacity(0.16)
        public static let violet = Color(red: 0.56, green: 0.44, blue: 1.0)
        public static let violetTint = Color(red: 0.56, green: 0.44, blue: 1.0).opacity(0.16)
    }

    // MARK: - 8pt Spacing Rhythm

    public enum Spacing: Sendable {
        /// `4 pt` — Inline icon-to-label gap.
        public static let xs: CGFloat = 4
        /// `8 pt` — Tight element pairing (label + value).
        public static let sm: CGFloat = 8
        /// `12 pt` — Compact grid gap and internal row padding.
        public static let md: CGFloat = 12
        /// `16 pt` — Standard `surfaceCard` padding and compact horizontal screen margins.
        public static let lg: CGFloat = 16
        /// `24 pt` — Section separation.
        public static let xl: CGFloat = 24
        /// `32 pt` — Major section breathing room.
        public static let xxl: CGFloat = 32
    }

    // MARK: - Concentric Corner Radii

    public enum Radius: Sendable {
        /// `18 pt` — Outer `surfaceCard` containers.
        public static let card: CGFloat = 18
        /// `12 pt` — Inner wells, input fields, and nested buttons.
        public static let innerWell: CGFloat = 12
    }

    // MARK: - Ergonomic & Readable Layout Constants

    public enum Layout: Sendable {
        /// `44 pt` — Minimum interactive tap target across iOS and iPadOS.
        public static let minTapTarget: CGFloat = 44
        /// `50 pt` — Recommended height for primary workout CTAs.
        public static let primaryCTAHeight: CGFloat = 50
        /// `680 pt` — Maximum readable prose/form width on iPad and macOS.
        public static let readableMaxWidth: CGFloat = 680
    }

    // MARK: - Typography Scale

    public enum Typography: Sendable {
        public static let screenTitle = Font.title.bold()
        public static let cardTitle = Font.title3.bold()
        public static let sectionHeader = Font.caption.weight(.bold)
        public static let numericInput = Font.body.monospacedDigit().weight(.semibold)
        public static let timerReadout = Font.title3.monospacedDigit().weight(.bold)
        public static let metadataPill = Font.caption.weight(.semibold)
    }

    // MARK: - Per-Tab Editorial Accent Identity

    public struct TabAccentTheme: Sendable {
        public let primary: Color
        public let onPrimary: Color
        public let tint: Color
        public let gradient: LinearGradient
        public let ambientTop: Color
        public let ambientMid: Color

        public init(
            primary: Color,
            onPrimary: Color,
            tint: Color,
            gradient: LinearGradient,
            ambientTop: Color,
            ambientMid: Color
        ) {
            self.primary = primary
            self.onPrimary = onPrimary
            self.tint = tint
            self.gradient = gradient
            self.ambientTop = ambientTop
            self.ambientMid = ambientMid
        }
    }

    public enum TabAccent: Sendable {
        /// Today — Electric Volt / Olive
        public static let today = TabAccentTheme(
            primary: Colors.volt,
            onPrimary: .black,
            tint: Colors.volt.opacity(0.18),
            gradient: Colors.voltGradient,
            ambientTop: Colors.volt.opacity(0.22),
            ambientMid: Colors.volt.opacity(0.06)
        )

        /// Programmes — Electric Cobalt / Periwinkle
        public static let programmes = TabAccentTheme(
            primary: Color(red: 0.42, green: 0.55, blue: 1.0),
            onPrimary: .white,
            tint: Color(red: 0.42, green: 0.55, blue: 1.0).opacity(0.18),
            gradient: LinearGradient(
                colors: [
                    Color(red: 0.45, green: 0.58, blue: 1.0),
                    Color(red: 0.28, green: 0.36, blue: 0.92)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            ambientTop: Color(red: 0.42, green: 0.55, blue: 1.0).opacity(0.26),
            ambientMid: Color(red: 0.30, green: 0.38, blue: 0.95).opacity(0.08)
        )

        /// Exercises — Emerald / Teal-Sage
        public static let exercises = TabAccentTheme(
            primary: Color(red: 0.18, green: 0.88, blue: 0.65),
            onPrimary: .black,
            tint: Color(red: 0.18, green: 0.88, blue: 0.65).opacity(0.18),
            gradient: LinearGradient(
                colors: [
                    Color(red: 0.22, green: 0.92, blue: 0.68),
                    Color(red: 0.08, green: 0.72, blue: 0.56)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            ambientTop: Color(red: 0.18, green: 0.88, blue: 0.65).opacity(0.22),
            ambientMid: Color(red: 0.10, green: 0.74, blue: 0.56).opacity(0.06)
        )

        /// History — Warm Coral / Sunset-Amber
        public static let history = TabAccentTheme(
            primary: Color(red: 1.0, green: 0.44, blue: 0.30),
            onPrimary: .white,
            tint: Color(red: 1.0, green: 0.44, blue: 0.30).opacity(0.18),
            gradient: LinearGradient(
                colors: [
                    Color(red: 1.0, green: 0.48, blue: 0.32),
                    Color(red: 0.92, green: 0.30, blue: 0.28)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            ambientTop: Color(red: 1.0, green: 0.44, blue: 0.30).opacity(0.24),
            ambientMid: Color(red: 0.96, green: 0.56, blue: 0.20).opacity(0.07)
        )
    }
}

public extension View {
    /// Applies the obsidian glass card surface and subtle top-to-bottom gradient rim stroke.
    func glassCard(cornerRadius: CGFloat = Theme.Radius.card) -> some View {
        self
            .background(Theme.Colors.surfaceCard, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Theme.Colors.glassRim, lineWidth: 0.75)
            )
    }

    /// Layers a pure `#000000` AMOLED base with an atmospheric top-to-AMOLED editorial gradient wash.
    func editorialAmbientBackground(accent: Theme.TabAccentTheme) -> some View {
        self.background {
            ZStack(alignment: .top) {
                Theme.Colors.surfaceBase
                    .ignoresSafeArea()

                RadialGradient(
                    colors: [accent.ambientTop, accent.ambientMid, .clear],
                    center: .top,
                    startRadius: 10,
                    endRadius: 340
                )
                .frame(height: 280)
                .ignoresSafeArea(edges: .top)

                LinearGradient(
                    colors: [accent.ambientMid, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 220)
                .ignoresSafeArea(edges: .top)
            }
        }
    }
}

// MARK: - Previews

private struct ThemeTokenPreview: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text("SURFACES")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                        Text("surfaceCard (Obsidian Glass)")
                            .font(.subheadline.weight(.semibold))
                        Text("surfaceElevated (12pt innerWell)")
                            .font(.caption.monospacedDigit())
                            .fontDesign(.rounded)
                            .padding(Theme.Spacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
                    }
                    .padding(Theme.Spacing.lg)
                    .glassCard()
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text("METRIC STATUS TOKENS")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)

                    HStack(spacing: Theme.Spacing.sm) {
                        statusSwatch("Optimal", color: Theme.Colors.optimal, tint: Theme.Colors.optimalTint)
                        statusSwatch("Moderate", color: Theme.Colors.moderate, tint: Theme.Colors.moderateTint)
                        statusSwatch("Strain", color: Theme.Colors.strain, tint: Theme.Colors.strainTint)
                        statusSwatch("Recovery", color: Theme.Colors.recovery, tint: Theme.Colors.recoveryTint)
                    }
                }
            }
            .padding(Theme.Spacing.lg)
        }
        .background(Theme.Colors.surfaceBase)
    }

    private func statusSwatch(_ label: String, color: Color, tint: Color) -> some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Spacing.sm)
            .background(tint, in: RoundedRectangle(cornerRadius: Theme.Radius.innerWell))
    }
}

#Preview("Dark Mode") {
    ThemeTokenPreview()
        .preferredColorScheme(.dark)
}

#Preview("Large Dynamic Type — Dark Mode") {
    ThemeTokenPreview()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
