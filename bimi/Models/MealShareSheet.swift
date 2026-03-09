import SwiftUI
import UIKit

/// Sheet that lets the user select up to 6 nutrients
/// and exports a shareable social image.
struct MealShareSheet: View {
    let meal: Meal
    let baseImage: UIImage?

    private let allNutrients: [NutrientDatum]

    @Environment(\.dismiss) private var dismiss
    @State private var selectedIDs: Set<UUID> = []
    @State private var isShowingShareController = false
    @State private var exportImage: UIImage?

    init(meal: Meal, image: UIImage?) {
        self.meal = meal
        self.baseImage = image
        self.allNutrients = meal.nutrients.nonZeroPairs()
    }

    private var selectedNutrients: [NutrientDatum] {
        let selected = allNutrients.filter { selectedIDs.contains($0.id) }
        // Descending by value for final layout
        return selected.sorted { $0.value > $1.value }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    if allNutrients.isEmpty {
                        Text("No nutrients available to share for this meal.")
                            .foregroundColor(.secondary)
                            .padding()
                        Spacer(minLength: 0)
                    } else {
                        nutrientSelectionSection

                        Divider()
                            .padding(.horizontal)

                        Text("Preview")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)

                        // Live preview of the final share card
                        GeometryReader { geo in
                            let width = geo.size.width
                            let aspect: CGFloat = 9.0 / 16.0
                            let height = width / aspect

                            ShareCardView(
                                mealTitle: meal.title.isEmpty ? "Meal" : meal.title,
                                image: baseImage,
                                nutrients: selectedNutrients
                            )
                            .frame(width: width, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                        .frame(height: UIScreen.main.bounds.width / (9.0 / 16.0))
                        .padding(.horizontal)

                        Spacer(minLength: 12)
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("Share meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share") {
                        generateShareImage()
                    }
                    .disabled(selectedNutrients.isEmpty || allNutrients.isEmpty)
                }
            }
        }
        .sheet(isPresented: $isShowingShareController, onDismiss: {
            exportImage = nil
        }) {
            if let exportImage = exportImage {
                ActivityView(activityItems: [exportImage])
            } else {
                Text("Nothing to share")
            }
        }
        .onAppear {
            // Preselect up to 6 top nutrients by value
            if selectedIDs.isEmpty {
                let top = allNutrients.sorted { $0.value > $1.value }.prefix(6)
                selectedIDs = Set(top.map { $0.id })
            }
        }
    }

    // MARK: - Nutrient selection UI (compact grid)

    private var nutrientSelectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Select nutrients")
                .font(.headline)
                .padding(.horizontal)

            Text("Pick up to 6 macros & micros to include in the export.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal)

            let columns = [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ]

            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(allNutrients) { nutrient in
                    nutrientChip(for: nutrient)
                }
            }
            .padding(.horizontal)

            Text("\(selectedIDs.count)/6 selected")
                .font(.caption2)
                .foregroundColor(.secondary)
                .padding(.horizontal)
        }
    }

    private func nutrientChip(for nutrient: NutrientDatum) -> some View {
        let isSelected = selectedIDs.contains(nutrient.id)
        return Button {
            toggleSelection(for: nutrient)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(nutrient.name)
                    .font(.caption)
                    .lineLimit(1)
                Text(formatNutrientValue(nutrient))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Color.green.opacity(0.2) : Color.white.opacity(0.06))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.green : Color.white.opacity(0.2), lineWidth: 1)
            )
            .cornerRadius(10)
        }
    }

    private func toggleSelection(for nutrient: NutrientDatum) {
        if selectedIDs.contains(nutrient.id) {
            selectedIDs.remove(nutrient.id)
        } else {
            // limit to 6
            guard selectedIDs.count < 6 else { return }
            selectedIDs.insert(nutrient.id)
        }
    }

    // MARK: - Export image

    private func generateShareImage() {
        guard !selectedNutrients.isEmpty else { return }

        // Use same layout as preview: screen width + 9:16 card ratio
        let aspect: CGFloat = 9.0 / 16.0
        let width = UIScreen.main.bounds.width
        let height = width / aspect

        let content = ShareCardView(
            mealTitle: meal.title.isEmpty ? "Meal" : meal.title,
            image: baseImage,
            nutrients: selectedNutrients
        )
        .frame(width: width, height: height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = UIScreen.main.scale

        if let uiImage = renderer.uiImage {
            exportImage = uiImage
            isShowingShareController = true
        }
    }
}

// MARK: - Share card UI (actual image content)

struct ShareCardView: View {
    let mealTitle: String
    let image: UIImage?
    let nutrients: [NutrientDatum]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black,
                    Color(red: 0.05, green: 0.05, blue: 0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 28) {
                // Meal image
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 280)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color.white.opacity(0.05))
                        Image(systemName: "photo")
                            .font(.system(size: 40))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .frame(height: 280)
                }

                // Title
                Text(mealTitle)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)              // allow wrapping onto multiple lines
                    .minimumScaleFactor(0.8)   // gently shrink if still too long


                // Nutrients in two columns
                if !nutrients.isEmpty {
                    nutrientGrid
                }

                Spacer()

                // Watermark
                HStack(spacing: 8) {
                    Image("LoadingLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 18)

                    Text("BIMI")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.white.opacity(0.85))
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 36)
        }
    }

    private var nutrientGrid: some View {
        let maxValue = nutrients.map { $0.value }.max() ?? 1

        let cols = [
            GridItem(.flexible(), spacing: 14),
            GridItem(.flexible(), spacing: 14)
        ]

        return LazyVGrid(columns: cols, alignment: .leading, spacing: 14) {
            ForEach(nutrients) { n in
                let ratio = max(0.0, min(1.0, n.value / maxValue))
                let color = Color(
                    hue: 0.33,                         // green-ish
                    saturation: 0.8,
                    brightness: 0.3 + 0.5 * ratio      // brighter → higher value
                )

                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(color)
                        .frame(width: 18, height: 18)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(n.name)
                            .font(.callout.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(formatNutrientValue(n))
                            .font(.footnote)
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
            }
        }
    }
}

// MARK: - UIKit share bridge

struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}

// MARK: - Local nutrient value formatter

private func formatNutrientValue(_ d: NutrientDatum) -> String {
    let unit = d.unit.lowercased()
    if unit.contains("kcal") {
        return String(format: "%.0f %@", d.value, d.unit)
    }
    if unit == "g" {
        return String(format: d.value >= 1 ? "%.1f g" : "%.0f g", d.value)
    }
    if unit == "mg" {
        return String(format: d.value >= 1 ? "%.0f mg" : "%.1f mg", d.value)
    }
    if unit.contains("µg") || unit.contains("ug") {
        return String(format: "%.0f µg", d.value)
    }
    return String(format: "%.2f %@", d.value, d.unit)
}
