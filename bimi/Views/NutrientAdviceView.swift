//
//  NutrientAdviceView.swift
//  bimi
//
//  Created by Alvi Moreno on 19/02/2026.
//

import SwiftUI
import Charts

struct NutrientAdviceView: View {
    @ObservedObject private var dataManager = DataManager.shared

    let nutrient: NutrientType
    let timeFrame: DTTimeFrame

    @State private var advice: String = ""
    @State private var mealsRaw: String = ""
    @State private var lastUpdated: Date? = nil

    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    private let cacheHours: TimeInterval = 24 * 60 * 60

    private var nutrientEngine: NutrientEngine {
        if let latest = dataManager.meals.map(\.timestamp).max() {
            return NutrientEngine(meals: dataManager.meals, now: latest)
        } else {
            return NutrientEngine(meals: dataManager.meals)
        }
    }

    private var cacheKey: String {
        "nutrientAdvice.\(nutrientKey).\(timeFrame.rawValue)"
    }

    private var nutrientKey: String {
        nutrient.rawValue
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
    }

    private var compoundAssetName: String {
        // You can later add assets like:
        // Compound_calcium, Compound_vitamin_c, etc.
        "Compound_\(nutrientKey)"
    }

    private var isStale: Bool {
        guard let lastUpdated else { return true }
        return Date().timeIntervalSince(lastUpdated) >= cacheHours
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {

                header

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundColor(.red)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.red.opacity(0.08)))
                }

                adviceSection

                considerEatingSection

                chartSection
            }
            .padding()
        }
        .navigationTitle(nutrient.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isLoading { LoadingOverlay(showTitle: false) }
        }
        .task {
            await loadCached()
            if isStale {
                await refresh()
            }
        }
    }

    // MARK: - UI

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.08))
                    .frame(width: 44, height: 44)

                // If the asset doesn't exist yet, this will just render blank (no crash).
                Image(compoundAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .opacity(0.95)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(nutrient.rawValue)
                    .font(.title3.bold())
                Text(timeFrame.rawValue)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                Task { await refresh(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .disabled(isLoading)
        }
    }

    private var adviceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Bimi advice")
                    .font(.headline)
                Spacer()
                if let lastUpdated {
                    Text(lastUpdated, style: .date)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if advice.isEmpty && !isLoading {
                Text("No advice yet.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else {
                Text(advice)
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.gray.opacity(0.06)))
    }

    private var considerEatingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Consider eating")
                .font(.headline)

            if mealsRaw.isEmpty && !isLoading {
                Text("No meal ideas yet.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(formattedMealLines(), id: \.self) { line in
                        Text(line)
                            .font(.subheadline)
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.gray.opacity(0.06)))
    }

    private var chartSection: some View {
        let summary = nutrientEngine.summary(for: nutrient, in: timeFrame, profile: dataManager.userProfile)
        let points = summary.series

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(nutrient.rawValue) history")
                        .font(.headline)
                    Text(timeFrame.rawValue)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text(nutrient.getUnit())
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if points.isEmpty {
                Text("No data yet for this period.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.06)))
            } else {
                chartBars(for: points)
            }
        }
    }

    private func chartBars(for rawPoints: [(date: Date, value: Double)]) -> some View {
        let points = rawPoints.sorted { $0.date < $1.date }
        let minWidth = max(320.0, Double(points.count) * 28.0)

        return ScrollView(.horizontal, showsIndicators: false) {
            Chart {
                ForEach(points, id: \.date) {
                    BarMark(
                        x: .value("Date", $0.date),
                        y: .value("Value", $0.value)
                    )
                    .cornerRadius(6)
                }
            }
            .frame(width: minWidth, height: 220)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.06)))
    }

    // MARK: - Prompt building + refresh

    private func refresh(force: Bool = false) async {
        if !force && !isStale { return }

        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        let profile = dataManager.userProfile

        guard let targetInfo = NutrientRequirements.dailyTarget(for: nutrient, profile: profile),
              targetInfo.amountPerDay > 0 else {
            errorMessage = "No target available for this nutrient."
            return
        }

        let summary = nutrientEngine.summary(for: nutrient, in: timeFrame, profile: profile)
        let metPercent = min(max((summary.currentValue / targetInfo.amountPerDay) * 100.0, 0), 999)
        let metPercentRounded = Int(metPercent.rounded())

        // Prompt 1 (<=150 words, formal, no conversational fluff)
        let prompt1 = """
        The user has met \(metPercentRounded)% of their \(nutrient.rawValue) target. What are potential long term implications of this? Explain in a short, formal paragraph strictly limited to 150 words. Get straight to the point, don't restate the evidence or use conversation-like words.
        """

        // Prompt 2 (exact format)
        let prompt2 = """
        List 10 meal ideas with high \(nutrient.rawValue) content. Next to each meal, highlight the food item/ingredient that is the source of this in this exact style: "-orange juice: orange" or "-guacamole & nachos: avocado". Output exactly 10 lines, each starting with "-".
        """

        do {
            let adviceText = try await OpenAIService.shared.generateText(user: prompt1, maxTokens: 220)
            let mealsText = try await OpenAIService.shared.generateText(user: prompt2, maxTokens: 260)

            advice = adviceText
            mealsRaw = mealsText
            lastUpdated = Date()

            saveCache()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func formattedMealLines() -> [String] {
        mealsRaw
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(10)
            .map { line in
                line.hasPrefix("-") ? line : "- \(line)"
            }
    }

    // MARK: - Cache

    private struct CachePayload: Codable {
        let advice: String
        let mealsRaw: String
        let lastUpdated: Date
    }

    private func saveCache() {
        guard let lastUpdated else { return }
        let payload = CachePayload(advice: advice, mealsRaw: mealsRaw, lastUpdated: lastUpdated)
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private func loadCached() async {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let payload = try? JSONDecoder().decode(CachePayload.self, from: data) else {
            return
        }
        advice = payload.advice
        mealsRaw = payload.mealsRaw
        lastUpdated = payload.lastUpdated
    }
}
