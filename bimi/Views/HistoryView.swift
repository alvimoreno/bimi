import SwiftUI
import UIKit

struct HistoryView: View {
    @ObservedObject private var dataManager = DataManager.shared
    @State private var selectedMeal: Meal?    // Drive sheet directly from the selection

    var body: some View {
        Group {
            if dataManager.meals.isEmpty {
                emptyStateView
            } else {
                mealListView
            }
        }
        .navigationTitle("History")
        .navigationBarTitleDisplayMode(.inline)
        // Present the sheet using the selected item
        .sheet(item: $selectedMeal) { meal in
            MealPreviewView(meal: meal)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "clock")
                .font(.system(size: 72))
                .foregroundColor(.gray)
            Text("No meals yet")
                .font(.headline)
            Text("Capture or import a meal to see it here.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding()
    }

    private var mealListView: some View {
        List {
            ForEach(dataManager.meals.sorted(by: { $0.timestamp > $1.timestamp })) { meal in
                Button {
                    // Select meal to show in sheet
                    selectedMeal = meal
                } label: {
                    HStack(spacing: 12) {
                        mealThumbnail(for: meal)
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(meal.title.isEmpty ? "Meal" : meal.title)
                                .font(.headline)
                                .lineLimit(1)

                            Text(meal.timestamp, style: .date)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if let comment = meal.comment, !comment.isEmpty {
                            Image(systemName: "text.bubble")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                // 👉 Right-swipe (leading edge) to repeat meal
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        dataManager.repeatMeal(meal)
                    } label: {
                        Label("Repeat meal", systemImage: "arrow.clockwise.circle")
                    }
                    .tint(.blue)
                }
            }
            .onDelete(perform: deleteMeals)   // Left-swipe delete stays
        }
        .listStyle(.insetGrouped)
    }

    private func deleteMeals(at offsets: IndexSet) {
        let items = dataManager.meals.sorted(by: { $0.timestamp > $1.timestamp })
        for index in offsets {
            let meal = items[index]
            dataManager.deleteMeal(meal)
        }
    }

    private func mealThumbnail(for meal: Meal) -> some View {
        if let uiImage = loadImage(for: meal) {
            return AnyView(
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            )
        } else {
            return AnyView(
                ZStack {
                    Color(.secondarySystemBackground)
                    Image(systemName: "photo")
                        .foregroundColor(.secondary)
                }
            )
        }
    }

    private func loadImage(for meal: Meal) -> UIImage? {
        let path = meal.imagePath
        if path.hasPrefix("/") {
            return UIImage(contentsOfFile: path)
        } else {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let full = documents.appendingPathComponent(path).path
            return UIImage(contentsOfFile: full)
        }
    }
}
