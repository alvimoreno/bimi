import SwiftUI

/// Detail screen for the Vectiva chart.
/// Shows one row per nutrient with its score and a horizontal fractured bar.
struct VectivaDetailView: View {
    let bars: [RadialBarDatum]
    let highlightedLabel: String?
    let timeFrame: DTTimeFrame

    // Alphabetical, case-insensitive
    private var sortedBars: [RadialBarDatum] {
        bars.sorted {
            $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if sortedBars.isEmpty {
                    Text("No nutrients available yet. Add meals to see your Vectiva breakdown here.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.gray.opacity(0.06))
                        )
                } else {
                    ForEach(sortedBars) { bar in
                        if let nutrient = NutrientType.allCases.first(where: { $0.rawValue == bar.label }) {
                            NavigationLink {
                                NutrientAdviceView(nutrient: nutrient, timeFrame: timeFrame)
                            } label: {
                                nutrientRow(for: bar)
                            }
                            .buttonStyle(.plain)
                        } else {
                            nutrientRow(for: bar)
                        }
                    }
                }

                // MARK: - About Vectiva + Sources

                Divider()
                    .padding(.top, 8)

                aboutVectivaSection
            }
            .padding()
        }
        .navigationTitle("Vectiva")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Subviews

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nutrient breakdown")
                .font(.title3.bold())

            Text("Each row shows how close you are to 100% of your optimized intake for that nutrient.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .padding(.bottom, 4)
    }

    private func nutrientRow(for bar: RadialBarDatum) -> some View {
        // value / target = fraction of target. In Vectiva, target is normalized to 1.0
        let target = max(bar.target, 0.0001)
        let fraction = max(0.0, min(bar.value / target, 1.0))
        let percent = fraction * 100.0

        let isHighlighted = (bar.label == highlightedLabel) || bar.isHighlighted

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(bar.label)
                    .font(.headline)

                Spacer()

                Text(String(format: "%.0f%% of target", percent))
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            HorizontalVectivaBar(
                value: fraction,
                color: bar.color,
                isHighlighted: isHighlighted
            )
        }
        .padding(.vertical, 4)
    }

    private var aboutVectivaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("About Vectiva")
                .font(.subheadline.bold())

            Text("Vectiva is a general wellness score that summarizes how your diet compares to common nutrition targets based on your logged meals. It is not medical advice, diagnosis, or a clinical risk score.")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack {
                Spacer()
                NavigationLink(destination: SourcesView()) {
                    Text("Sources")
                        .font(.caption)
                        .underline()
                        .foregroundColor(.blue)
                }
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - Horizontal fractured bar (per nutrient)

/// Single nutrient bar: faint full-length target + fractured bright portion up to `value`.
struct HorizontalVectivaBar: View {
    /// 0–1 fraction of target
    let value: Double
    let color: Color
    let isHighlighted: Bool

    @State private var phase: Double = 0.0

    var body: some View {
        GeometryReader { geo in
            let fullWidth = geo.size.width
            let barHeight = geo.size.height * 0.6
            let centerY = geo.size.height / 2

            // Same opacity idea as radial chart: low-opacity guide, high-opacity realized
            let targetOpacity: Double = isHighlighted ? 0.25 : 0.18
            let valueOpacity: Double = isHighlighted ? 0.95 : 0.75

            let clamped = max(0.0, min(value, 1.0))

            ZStack(alignment: .leading) {
                // Soft full target bar
                RoundedRectangle(cornerRadius: barHeight / 2)
                    .fill(color.opacity(targetOpacity))
                    .frame(width: fullWidth, height: barHeight)
                    .position(x: fullWidth / 2, y: centerY)

                // Fractured animated filled portion
                FracturedLinearBar(
                    fraction: clamped,
                    color: color.opacity(valueOpacity),
                    seed: 42,
                    phase: phase
                )
                .frame(width: fullWidth, height: barHeight)
                .position(x: fullWidth / 2, y: centerY)
            }
        }
        .frame(height: 22)
        .onAppear {
            phase = 0
            withAnimation(
                .linear(duration: 8)
                    .repeatForever(autoreverses: false)
            ) {
                phase = 1
            }
        }
    }
}

/// Fractured tiling pattern in a horizontal bar, reusing the same “missing tiles + shimmer” concept
/// as the radial Vectiva chart, but in a flat bar.
private struct FracturedLinearBar: View {
    var fraction: Double       // 0–1 of the width to fill
    var color: Color
    var seed: Int
    var phase: Double          // 0–1, drives rotation/shimmer over time

    var body: some View {
        Canvas { context, size in
            let width = size.width * CGFloat(max(0.0, min(fraction, 1.0)))
            let height = size.height

            guard width > 0, height > 0 else { return }

            // Grid resolution
            let cols = max(8, Int(width / 10))  // more columns for wider bars
            let rows = 4

            let cellW = width / CGFloat(cols)
            let cellH = height / CGFloat(rows)

            let emptyFraction = 0.5   // about half the tiles missing
            let phaseWrapped = phase - floor(phase)
            let twoPi = Double.pi * 2.0

            for c in 0..<cols {
                for r in 0..<rows {
                    let cellIndex = c * 100 + r

                    // Decide if this tile exists (fracture pattern)
                    let rnd = pseudoRandom01Linear(seed: seed, index: cellIndex, salt: 77)
                    if rnd < emptyFraction { continue }

                    let x = CGFloat(c) * cellW
                    let y = CGFloat(r) * cellH

                    // Shimmering opacity
                    let noise = pseudoRandom01Linear(seed: seed, index: cellIndex, salt: 321)
                    let flickerPhase = phaseWrapped + noise
                    let raw = 0.5 + 0.5 * sin(twoPi * flickerPhase)
                    let flickerOpacity = 0.5 + raw * 0.5     // 0.5–1.0

                    // Rounded rect tile
                    let tileRect = CGRect(
                        x: x + cellW * 0.1,
                        y: y + cellH * 0.15,
                        width: cellW * 0.8,
                        height: cellH * 0.7
                    )

                    var path = Path(
                        roundedRect: tileRect,
                        cornerRadius: min(cellW, cellH) * 0.4
                    )

                    // Slight rotation per tile
                    let rotationRnd = pseudoRandom01Linear(seed: seed, index: cellIndex, salt: 999)
                    let angle = rotationRnd * .pi * 2.0

                    let cx = tileRect.midX
                    let cy = tileRect.midY

                    let transform = CGAffineTransform.identity
                        .translatedBy(x: cx, y: cy)
                        .rotated(by: angle)
                        .translatedBy(x: -cx, y: -cy)

                    path = path.applying(transform)

                    context.fill(path, with: .color(color.opacity(flickerOpacity)))
                }
            }
        }
        .compositingGroup()
    }
}

// MARK: - Local pseudo-random helper (separate name from the radial chart one)

private func pseudoRandom01Linear(seed: Int, index: Int, salt: Int) -> Double {
    var n = seed &+ index &* 1103515245 &+ salt &* 12345
    n ^= (n >> 13)
    n &*= 0x5bd1e995
    let v = UInt32(truncatingIfNeeded: n) % 10_000
    return Double(v) / 10_000.0
}

// MARK: - Preview

#Preview {
    let sampleBars: [RadialBarDatum] = [
        RadialBarDatum(label: "Calories", value: 0.78, target: 1.0, color: .teal,   isHighlighted: true),
        RadialBarDatum(label: "Protein",  value: 0.95, target: 1.0, color: .white,  isHighlighted: false),
        RadialBarDatum(label: "Carbs",    value: 0.62, target: 1.0, color: .orange, isHighlighted: false),
        RadialBarDatum(label: "Fat",      value: 0.40, target: 1.0, color: .yellow, isHighlighted: false),
        RadialBarDatum(label: "Fiber",    value: 0.20, target: 1.0, color: .cyan,   isHighlighted: false)
    ]

    NavigationStack {
        VectivaDetailView(
            bars: sampleBars,
            highlightedLabel: "Calories",
            timeFrame: .weekly   // or whatever case exists in your DTTimeFrame
        )
    }
}
