import Foundation
import SwiftUI

final class DataManager: ObservableObject {
    static let shared = DataManager()

    @Published var meals: [Meal] = []
    @Published var userProfile: UserProfile = .init()

    private let mealsKey = "savedMeals"
    private let userProfileKey = "userProfile"

    private init() { loadData() }

    // MARK: - Persistence

    func saveMeal(_ meal: Meal) {
        meals.append(meal)
        saveMeals()
    }

    // Persist edits to an existing meal by id (full replacement)
    func updateMeal(_ updated: Meal) {
        if let idx = meals.firstIndex(where: { $0.id == updated.id }) {
            meals[idx] = updated
            saveMeals()
        }
    }

    // In-place mutate + persist (convenient for small field changes)
    func updateMeal(id: UUID, mutate: (inout Meal) -> Void) {
        if let idx = meals.firstIndex(where: { $0.id == id }) {
            mutate(&meals[idx])
            saveMeals()
        }
    }

    func deleteMeal(_ meal: Meal) {
        meals.removeAll { $0.id == meal.id }
        deleteImageIfExists(at: meal.imagePath)
        saveMeals()
    }

    /// Duplicate an existing meal as a new record with a new id and current timestamp.
    func repeatMeal(_ meal: Meal) {
        let newMeal = Meal(
            id: UUID(),
            imagePath: meal.imagePath,
            nutrients: meal.nutrients,
            timestamp: Date(),                    // "now" for the repeated meal
            comment: meal.comment,
            title: meal.title,
            items: meal.items,
            stage2Items: meal.stage2Items,
            cameraDistanceMeters: meal.cameraDistanceMeters
        )
        saveMeal(newMeal)
    }

    func updateUserProfile(_ profile: UserProfile) {
        userProfile = profile
        saveUserProfile()
    }

    private func saveMeals() {
        if let data = try? JSONEncoder().encode(meals) {
            UserDefaults.standard.set(data, forKey: mealsKey)
        }
    }

    private func saveUserProfile() {
        if let data = try? JSONEncoder().encode(userProfile) {
            UserDefaults.standard.set(data, forKey: userProfileKey)
        }
    }

    private func loadData() {
        if let mealsData = UserDefaults.standard.data(forKey: mealsKey),
           let decodedMeals = try? JSONDecoder().decode([Meal].self, from: mealsData) {
            meals = decodedMeals
        }
        if let profileData = UserDefaults.standard.data(forKey: userProfileKey),
           let decodedProfile = try? JSONDecoder().decode(UserProfile.self, from: profileData) {
            userProfile = decodedProfile
        }
    }

    // MARK: - Image path helpers

    func imageURL(for imagePath: String) -> URL {
        if imagePath.hasPrefix("/") {
            // legacy absolute path
            return URL(fileURLWithPath: imagePath)
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            return docs.appendingPathComponent(imagePath)
        }
    }

    func deleteImageIfExists(at imagePath: String) {
        let url = imageURL(for: imagePath)
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Insights helpers

    func getMealsForTimeFrame(_ timeFrame: DTTimeFrame) -> [Meal] {
        let calendar = Calendar.current
        let now = Date()

        let filteredMeals: [Meal]
        switch timeFrame {
        case .daily:
            let startOfDay = calendar.startOfDay(for: now)
            filteredMeals = meals.filter { $0.timestamp >= startOfDay }

        case .weekly:
            let startOfWeek = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
            filteredMeals = meals.filter { $0.timestamp >= startOfWeek }

        case .monthly:
            let startOfMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
            filteredMeals = meals.filter { $0.timestamp >= startOfMonth }

        case .yearly:
            let startOfYear = calendar.dateInterval(of: .year, for: now)?.start ?? now
            filteredMeals = meals.filter { $0.timestamp >= startOfYear }
        }

        return filteredMeals.sorted { $0.timestamp > $1.timestamp }
    }
}
