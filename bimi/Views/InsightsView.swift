import SwiftUI
import Charts

struct InsightsView: View {
    @ObservedObject private var dataManager = DataManager.shared
    @State private var selectedNutrient: NutrientType = .calories
    @State private var selectedTimeFrame: DTTimeFrame = .weekly
    @State private var showVectivaDetail = false

    private var nutrientEngine: NutrientEngine {
        if let latest = dataManager.meals.map(\.timestamp).max() {
            return NutrientEngine(meals: dataManager.meals, now: latest)
        } else {
            return NutrientEngine(meals: dataManager.meals)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !dataManager.meals.isEmpty {
                    vectivaSection
                    trendChart
                } else {
                    emptyState
                }

                controls

                if !dataManager.meals.isEmpty {
                    currentStatusRow
                    summaryRows
                    targetSection
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 16)
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Vectiva section

    private var vectivaSection: some View {
        let profile = dataManager.userProfile
        let engine = nutrientEngine

        let bars: [RadialBarDatum] = NutrientType.allCases.compactMap { nutrient in
            guard let targetInfo = NutrientRequirements.dailyTarget(for: nutrient, profile: profile),
                  targetInfo.amountPerDay > 0 else {
                return nil
            }

            let summary = engine.summary(
                for: nutrient,
                in: selectedTimeFrame,
                profile: profile
            )

            let current = summary.currentValue
            let target = targetInfo.amountPerDay

            let rawRatio = target > 0 ? current / target : 0
            let normalized = min(max(rawRatio, 0.0), 1.0)

            return RadialBarDatum(
                label: nutrient.rawValue,
                value: normalized,
                target: 1.0,
                color: colorForScore(normalized),
                isHighlighted: nutrient == selectedNutrient
            )
        }

        guard !bars.isEmpty else {
            return AnyView(EmptyView())
        }

        let averageCoverage = bars
            .map { $0.value / max($0.target, 0.0001) }
            .reduce(0.0, +) / Double(bars.count)

        let label = vectivaLabel(for: averageCoverage)

        let sortedBars = bars.sorted {
            $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }

        return AnyView(
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vectiva Chart")
                        .font(.headline)
                    Text("How your \(selectedTimeFrame.rawValue.lowercased()) diet compares to your optimum state.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                RadialBarChartView(
                    data: bars,
                    innerHoleRatio: 0.35,
                    centerTitle: label,
                    centerSubtitle: "Vectiva",
                    centerColor: colorForScore(averageCoverage)
                )
                .frame(height: 260)
                .contentShape(Rectangle())
                .onTapGesture {
                    showVectivaDetail = true
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.gray.opacity(0.06))
            )
            .background(
                NavigationLink(
                    destination: VectivaDetailView(
                        bars: sortedBars,
                        highlightedLabel: selectedNutrient.rawValue,
                        timeFrame: selectedTimeFrame
                    ),
                    isActive: $showVectivaDetail
                ) {
                    EmptyView()
                }
                .hidden()
            )
        )
    }

    // MARK: - Vectiva label

    private func vectivaLabel(for score: Double) -> String {
        switch score {
        case let x where x >= 0.90: return "Excellent"
        case let x where x >= 0.75: return "Good"
        case let x where x >= 0.50: return "Mid"
        case let x where x >= 0.30: return "Low"
        default: return "NA"
        }
    }

    private func colorForScore(_ score: Double) -> Color {
        switch score {
        case let x where x >= 0.90: return .green
        case let x where x >= 0.75: return .green.opacity(0.7)
        case let x where x >= 0.50: return .orange
        default: return .red
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 12) {
            // Nutrient picker
            VStack(alignment: .leading, spacing: 6) {
                Text("Nutrient")
                    .font(.subheadline)
                    .bold()

                Picker("Nutrient", selection: $selectedNutrient) {
                    ForEach(NutrientType.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.gray.opacity(0.08))
                )
            }

            // Timeframe picker
            VStack(alignment: .leading, spacing: 6) {
                Text("Timeframe")
                    .font(.subheadline)
                    .bold()

                Picker("Timeframe", selection: $selectedTimeFrame) {
                    ForEach(DTTimeFrame.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    // MARK: - Trend chart

    private var trendChart: some View {
        let summary = nutrientEngine.summary(
            for: selectedNutrient,
            in: selectedTimeFrame,
            profile: dataManager.userProfile
        )
        let points = summary.series

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(selectedNutrient.rawValue) history")
                        .font(.headline)
                    Text(selectedTimeFrame.rawValue)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                HStack(spacing: 8) {
                    Circle().frame(width: 8, height: 8)
                    Text(selectedNutrient.getUnit())
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if points.isEmpty {
                Text("No data yet for this period. Add meals to start seeing your trends and stats here.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.06))
                    )
            } else {
                chartBars(for: points)
            }
        }
    }

    @ViewBuilder
    private func chartBars(for rawPoints: [(date: Date, value: Double)]) -> some View {
        let points = rawPoints.sorted { $0.date < $1.date }
        let minWidth = max(320.0, Double(points.count) * 28.0)

        ScrollView(.horizontal, showsIndicators: false) {
            Chart {
                ForEach(points, id: \.date) {
                    BarMark(x: .value("Date", $0.date),
                            y: .value("Value", $0.value))
                    .cornerRadius(6)
                }
            }
            .frame(width: minWidth, height: 220)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.06))
        )
    }

    // MARK: - Current status

    private var currentStatusRow: some View {
        let summary = nutrientEngine.summary(
            for: selectedNutrient,
            in: selectedTimeFrame,
            profile: dataManager.userProfile
        )

        return ColoredRow(
            color: summary.status.color,
            title: selectedNutrient.rawValue,
            subtitle: "Current • \(selectedTimeFrame.rawValue.lowercased())",
            trailingTop: "\(String(format: "%.1f", summary.currentValue)) \(selectedNutrient.getUnit())",
            trailingBottom: summary.status.rawValue
        )
    }

    // MARK: - Summary rows

    private var summaryRows: some View {
        let summary = nutrientEngine.summary(
            for: selectedNutrient,
            in: selectedTimeFrame,
            profile: dataManager.userProfile
        )

        return VStack(spacing: 10) {
            ColoredRow(
                color: .blue,
                title: "Average",
                subtitle: selectedTimeFrame.rawValue,
                trailingTop: String(format: "%.1f", summary.averageDaily),
                trailingBottom: selectedNutrient.getUnit()
            )
            ColoredRow(
                color: .green,
                title: "Max",
                subtitle: "Highest \(selectedTimeFrame.rawValue.lowercased()) day",
                trailingTop: String(format: "%.1f", summary.maxDaily),
                trailingBottom: selectedNutrient.getUnit()
            )
            ColoredRow(
                color: .orange,
                title: "Meals",
                subtitle: "Count in \(selectedTimeFrame.rawValue.lowercased())",
                trailingTop: "\(summary.mealCount)",
                trailingBottom: ""
            )
        }
    }

    // MARK: - Targets section (fixed version)

    private var targetSection: some View {
        let nutrient = selectedNutrient
        let isMacro = nutrient.isMacroLike
        let profile = dataManager.userProfile

        let targetInfo = NutrientRequirements.dailyTarget(for: nutrient, profile: profile)
        let unit = nutrient.getUnit()
        let headline = isMacro ? "Your daily target" : "Your weekly target"

        return VStack(alignment: .leading, spacing: 8) {
            Text(headline)
                .font(.subheadline)
                .bold()

            if let info = targetInfo {
                let perDay = info.amountPerDay
                let displayAmount = isMacro ? perDay : perDay * 7
                let isProfileBased = info.source == .profileSpecific && profile.isProfileComplete

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(format: "%.0f", displayAmount))
                        .font(.title2.bold())

                    Text(unit)
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(isProfileBased ? "Based on your profile" : "Not based on your profile")
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.blue.opacity(0.1))
                        )
                }

                // ✅ Explanation text (only once)
                Text(
                    isMacro
                    ? "This is the recommended average per day for \(nutrient.rawValue.lowercased())."
                    : "This is the recommended total per week for \(nutrient.rawValue.lowercased())."
                )
                .font(.caption)
                .foregroundColor(.secondary)

                // ✅ Sources link
                HStack {
                    Spacer()
                    NavigationLink(destination: SourcesView()) {
                        Text("Sources")
                            .font(.caption)
                            .underline()
                            .foregroundColor(.blue)
                    }
                }
                .padding(.top, 4)

            } else {
                Text("No reference target available yet for this nutrient.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.06))
        )
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar")
                .font(.system(size: 64))
                .foregroundColor(.gray)

            Text("No insights yet")
                .font(.headline)

            Text("Add a meal to start seeing your trends and stats here.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.06))
        )
    }
}

// MARK: - Reusable row

private struct ColoredRow: View {
    let color: Color
    let title: String
    let subtitle: String
    let trailingTop: String
    let trailingBottom: String

    var body: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(color)
                .frame(width: 6)
                .cornerRadius(3)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(trailingTop)
                    .font(.subheadline.bold())

                if !trailingBottom.isEmpty {
                    Text(trailingBottom)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.06))
        )
    }
}
