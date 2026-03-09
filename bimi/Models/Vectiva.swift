import SwiftUI

// MARK: - Deterministic pseudo-random helper

private func pseudoRandom01(seed: Int, index: Int, salt: Int) -> Double {
    // Simple integer mixer → [0, 1)
    var n = seed &+ index &* 1103515245 &+ salt &* 12345
    n ^= (n >> 13)
    n &*= 0x5bd1e995
    let v = UInt32(truncatingIfNeeded: n) % 10_000
    return Double(v) / 10_000.0
}

// MARK: - Data model

/// `value` and `target` are expected to be normalized 0–1
/// (0%–100% of target). The chart will clamp value ≤ target.
struct RadialBarDatum: Identifiable {
    let id = UUID()
    let label: String
    let value: Double      // realized fraction (0–1)
    let target: Double     // target fraction (usually 1.0)
    let color: Color       // base color (used directly)
    let isHighlighted: Bool
}

// MARK: - Donut-shaped radial bar segment (solid guide)

struct RadialBarSegment: Shape {
    var innerRadius: CGFloat
    var outerRadius: CGFloat
    var startAngle: Angle
    var endAngle: Angle

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)

        // Outer arc
        path.addArc(
            center: center,
            radius: outerRadius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )

        // Inner arc (backwards)
        path.addArc(
            center: center,
            radius: innerRadius,
            startAngle: endAngle,
            endAngle: startAngle,
            clockwise: true
        )

        path.closeSubpath()
        return path
    }
}

// MARK: - Fractured grid bar segment (tiles, some missing, animated, rotated)

struct FracturedGridBarSegment: View {
    var innerRadius: CGFloat
    /// Full possible radius for this bar (100% bar, typically = target radius)
    var fullOuterRadius: CGFloat
    /// Actual outer radius (truncates the pattern, e.g. realized value)
    var actualOuterRadius: CGFloat
    var startAngle: Angle
    var endAngle: Angle
    var color: Color
    var seed: Int
    /// Phase in [0, 1] – used ONLY for shimmer, not for geometric rotation
    var phase: Double

    var angleDivisions: Int = 10
    var radialDivisions: Int = 20
    var emptyFraction: Double = 0.50   // fraction of tiles that are empty

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            let startDeg = startAngle.degrees
            let endDeg = endAngle.degrees
            let spanDeg = endDeg - startDeg

            let angleStep = spanDeg / Double(angleDivisions)
            let totalRadial = fullOuterRadius - innerRadius
            let radialStep = totalRadial / CGFloat(radialDivisions)

            // Phase only drives shimmer (opacity), not the pattern geometry
            let phaseWrapped = phase - floor(phase)
            let twoPi = Double.pi * 2.0

            for a in 0..<angleDivisions {
                let a0Deg = startDeg + Double(a) * angleStep
                let a1Deg = a0Deg + angleStep
                let a0Rad = a0Deg * .pi / 180
                let a1Rad = a1Deg * .pi / 180

                for rIndex in 0..<radialDivisions {
                    let r0 = innerRadius + radialStep * CGFloat(rIndex)
                    let r1 = innerRadius + radialStep * CGFloat(rIndex + 1)

                    // Only tiles fully inside the actual radius are drawn
                    if r1 > actualOuterRadius { continue }

                    let cellIndex = a * 1000 + rIndex

                    // Decide whether this tile exists
                    let rnd = pseudoRandom01(seed: seed, index: cellIndex, salt: 77)
                    if rnd < emptyFraction { continue }

                    // --- Flicker / shimmer per tile (opacity animation) ---
                    let noise = pseudoRandom01(seed: seed, index: cellIndex, salt: 321)
                    let flickerPhase = phaseWrapped + noise
                    let raw = 0.5 + 0.5 * sin(twoPi * flickerPhase)
                    let flickerOpacity = 0.5 + raw * 0.5     // 0.5–1.0

                    // Compute tile corners (wedge-like quad)
                    let p0 = CGPoint(
                        x: center.x + cos(a0Rad) * r0,
                        y: center.y + sin(a0Rad) * r0
                    )
                    let p1 = CGPoint(
                        x: center.x + cos(a1Rad) * r0,
                        y: center.y + sin(a1Rad) * r0
                    )
                    let p2 = CGPoint(
                        x: center.x + cos(a1Rad) * r1,
                        y: center.y + sin(a1Rad) * r1
                    )
                    let p3 = CGPoint(
                        x: center.x + cos(a0Rad) * r1,
                        y: center.y + sin(a0Rad) * r1
                    )

                    // Center of the tile
                    let cx = (p0.x + p1.x + p2.x + p3.x) / 4
                    let cy = (p0.y + p1.y + p2.y + p3.y) / 4

                    // Approximate size of the tile
                    let rectWidth = max(1, hypot(p1.x - p0.x, p1.y - p0.y))
                    let rectHeight = max(1, hypot(p3.x - p0.x, p3.y - p0.y))
                    let tileRect = CGRect(
                        x: cx - rectWidth / 2,
                        y: cy - rectHeight / 2,
                        width: rectWidth,
                        height: rectHeight
                    )

                    // Static random rotation per tile (does NOT depend on phase)
                    let rotationRnd = pseudoRandom01(seed: seed, index: cellIndex, salt: 999)
                    let rotationAngle = rotationRnd * .pi * 2.0

                    // Build a rounded rect tile and rotate it around its center
                    var tilePath = Path()
                    tilePath.addRoundedRect(
                        in: tileRect,
                        cornerSize: CGSize(
                            width: min(rectWidth, rectHeight) * 0.45,
                            height: min(rectWidth, rectHeight) * 0.25
                        )
                    )

                    let transform = CGAffineTransform.identity
                        .translatedBy(x: cx, y: cy)
                        .rotated(by: rotationAngle)
                        .translatedBy(x: -cx, y: -cy)

                    tilePath = tilePath.applying(transform)

                    context.fill(
                        tilePath,
                        with: .color(color.opacity(flickerOpacity))
                    )
                }
            }
        }
        .compositingGroup()
    }
}

// MARK: - Radial bar chart view

struct RadialBarChartView: View {
    let data: [RadialBarDatum]
    var innerHoleRatio: CGFloat = 0.35
    var centerTitle: String
    var centerSubtitle: String?
    var centerColor: Color = .primary   // <- new

    var body: some View {
        // Drives continuous updates based on time
        TimelineView(.animation) { timeline in
            let cycleDuration: Double = 40      // one full turn every 40s
            let t = timeline.date.timeIntervalSinceReferenceDate
            let phase = (t.truncatingRemainder(dividingBy: cycleDuration)) / cycleDuration

            let rotationAngle = Angle.degrees(phase * 360.0)
            let shimmerPhase = phase * 4.0      // opacity shimmer, same for all bars

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let radius = size / 2
                let innerRadius = radius * innerHoleRatio

                let anglePerItem = 360.0 / Double(max(data.count, 1))
                let gapDegrees = 6.0

                ZStack {
                    // Rotating donut (bars only)
                    ZStack {
                        ForEach(Array(data.enumerated()), id: \.1.id) { index, item in
                            let baseAngle = Double(index) * anglePerItem
                            let start = baseAngle + gapDegrees / 2
                            let end = baseAngle + anglePerItem - gapDegrees / 2

                            // Treat target/value as normalized [0, 1]
                            let targetFraction = max(0.0, min(1.0, item.target))
                            let valueFractionRaw = max(0.0, min(1.0, item.value))
                            let valueFraction = min(valueFractionRaw, targetFraction)

                            let fullOuterRadius = innerRadius + (radius - innerRadius) * CGFloat(targetFraction)
                            let valueOuterRadius = innerRadius + (radius - innerRadius) * CGFloat(valueFraction)

                            // Same base color for target + realized;
                            // just different opacities + highlight.
                            let baseColor = item.color
                            let targetOpacity: Double = item.isHighlighted ? 0.25 : 0.18
                            let valueOpacity: Double = item.isHighlighted ? 0.95 : 0.75

                            let targetColor = baseColor.opacity(targetOpacity)
                            let valueColor = baseColor.opacity(valueOpacity)

                            let startAngle = Angle.degrees(start - 90)
                            let endAngle   = Angle.degrees(end - 90)

                            // Target guide ring
                            RadialBarSegment(
                                innerRadius: innerRadius,
                                outerRadius: fullOuterRadius,
                                startAngle: startAngle,
                                endAngle: endAngle
                            )
                            .fill(
                                LinearGradient(
                                    colors: [
                                        targetColor.opacity(0.4),
                                        targetColor
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            // Realized portion – fractured & shimmering, but NOT spinning
                            let baseSeed = index &* 73856093 &+ 19

                            FracturedGridBarSegment(
                                innerRadius: innerRadius,
                                fullOuterRadius: fullOuterRadius,
                                actualOuterRadius: valueOuterRadius,
                                startAngle: startAngle,
                                endAngle: endAngle,
                                color: valueColor,
                                seed: baseSeed,
                                phase: shimmerPhase   // only used for opacity now
                            )
                            .shadow(radius: item.isHighlighted ? 5 : 3)
                        }
                    }
                    .rotationEffect(rotationAngle)   // <- one rotation for the whole donut

                    // Static center label (does NOT rotate)
                    VStack(spacing: 4) {
                        Text(centerTitle)
                            .font(.headline)
                            .foregroundColor(centerColor)
                        if let subtitle = centerSubtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundColor(centerColor.opacity(0.7))
                        }
                    }
                    .multilineTextAlignment(.center)
                    .position(center)
                }
            }
        }
    }
}




// MARK: - Demo wrapper (optional for Canvas / previews)

struct RadialBarChartDemo: View {
    private let sampleData: [RadialBarDatum] = [
        RadialBarDatum(label: "Calories", value: 0.78, target: 1.0, color: .teal,   isHighlighted: true),
        RadialBarDatum(label: "Protein",  value: 0.95, target: 1.0, color: .white,  isHighlighted: false),
        RadialBarDatum(label: "Carbs",    value: 0.78, target: 1.0, color: .orange, isHighlighted: false),
        RadialBarDatum(label: "Fat",      value: 0.70, target: 1.0, color: .yellow, isHighlighted: false),
        RadialBarDatum(label: "Fiber",    value: 0.18, target: 1.0, color: .cyan,   isHighlighted: false),
        RadialBarDatum(label: "Sugar",    value: 0.45, target: 1.0, color: .brown,  isHighlighted: false)
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.03, blue: 0.05),
                    Color(red: 0.07, green: 0.07, blue: 0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialBarChartView(
                data: sampleData,
                innerHoleRatio: 0.35,
                centerTitle: "Excellent",
                centerSubtitle: "Vectiva score"
            )
            .frame(width: 300, height: 300)
        }
        .preferredColorScheme(.dark)
    }
}

struct RadialBarChartDemo_Previews: PreviewProvider {
    static var previews: some View {
        RadialBarChartDemo()
    }
}
