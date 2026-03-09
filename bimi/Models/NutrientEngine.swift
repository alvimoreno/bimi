//
//  DailyTargets.swift
//  bimi
//
//  Created by Alvi Moreno on 01/12/2025.
//

import Foundation

// MARK: - Summary used by InsightsView

struct NutrientSummary {
    let series: [(date: Date, value: Double)]   // per-day totals
    let currentValue: Double                    // value shown in "Current" row
    let averageDaily: Double                    // average per day over the window
    let maxDaily: Double                        // max daily intake in the window
    let minDaily: Double                        // min daily intake in the window
    let mealCount: Int                          // number of meals in the window
    let status: NutrientStatus                  // Low / Sufficient / High
}

// MARK: - Central engine for aggregating nutrients over time windows

struct NutrientEngine {

    let meals: [Meal]
    let calendar: Calendar
    let now: Date

    init(meals: [Meal], calendar: Calendar = .current, now: Date = Date()) {
        self.meals = meals
        self.calendar = calendar
        self.now = now
    }

    // Public API

    func summary(
        for nutrient: NutrientType,
        in timeFrame: DTTimeFrame,
        profile: UserProfile
    ) -> NutrientSummary {

        let periodMeals = meals(in: timeFrame)
        let perDay = dailyTotals(for: nutrient, from: periodMeals)

        let total    = perDay.reduce(0) { $0 + $1.value }
        let maxDaily = perDay.map(\.value).max() ?? 0
        let minDaily = perDay.map(\.value).min() ?? 0

        let start = startDate(for: timeFrame)
        let daySpan = max(1, (calendar.dateComponents([.day], from: start, to: now).day ?? 0) + 1)
        let averageDaily = daySpan > 0 ? total / Double(daySpan) : 0

        // For macros: "current" = today's total if present.
        // For micros: "current" = smoothed daily average over the whole period.
        let latestDayValue = perDay.last?.value ?? 0
        let valueForStatusAndDisplay: Double = nutrient.isMacroLike ? latestDayValue : averageDaily

        let st = nutrient.status(value: valueForStatusAndDisplay, profile: profile)

        return NutrientSummary(
            series: perDay,
            currentValue: valueForStatusAndDisplay,
            averageDaily: averageDaily,
            maxDaily: maxDaily,
            minDaily: minDaily,
            mealCount: periodMeals.count,
            status: st
        )

    }

    // MARK: - Internals

    private func meals(in timeFrame: DTTimeFrame) -> [Meal] {
        let start = startDate(for: timeFrame)
        return meals.filter { $0.timestamp >= start && $0.timestamp <= now }
    }


    private func startDate(for timeFrame: DTTimeFrame) -> Date {
        switch timeFrame {
        case .daily:
            return calendar.startOfDay(for: now)
        case .weekly:
            return calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        case .monthly:
            return calendar.dateInterval(of: .month, for: now)?.start ?? now
        case .yearly:
            return calendar.dateInterval(of: .year, for: now)?.start ?? now
        }
    }

    /// Sum nutrient per calendar day: [(startOfDay, totalValue)]
    private func dailyTotals(for nutrient: NutrientType, from meals: [Meal]) -> [(date: Date, value: Double)] {
        var buckets: [Date: Double] = [:]

        for meal in meals {
            let day = calendar.startOfDay(for: meal.timestamp)
            let v = nutrient.getValue(from: meal)
            guard v > 0 else { continue }
            buckets[day, default: 0] += v
        }

        let sortedDays = buckets.keys.sorted()
        return sortedDays.map { day in
            (date: day, value: buckets[day] ?? 0)
        }
    }
}

// MARK: - Per-user requirement calculations

func calorieTarget(for profile: UserProfile) -> Double {
    guard let weight = profile.weight,
          let height = profile.height,
          let age = profile.age else {
        return 2200 // fallback generic
    }

    let gender = profile.gender ?? .other
    let activityLevel = profile.exerciseLevel ?? .medium

    // Mifflin–St Jeor BMR
    let bmr: Double
    switch gender {
    case .male:
        bmr = 10 * weight + 6.25 * height - 5 * Double(age) + 5
    case .female:
        bmr = 10 * weight + 6.25 * height - 5 * Double(age) - 161
    case .other:
        // neutral average of male/female constants
        bmr = 10 * weight + 6.25 * height - 5 * Double(age) - 78
    }

    let activityFactor: Double
    switch activityLevel {
    case .low:    activityFactor = 1.2
    case .medium: activityFactor = 1.45
    case .high:   activityFactor = 1.7
    }

    return bmr * activityFactor
}

func proteinTarget(for profile: UserProfile) -> Double? {
    guard let weight = profile.weight else { return nil }

    let activityLevel = profile.exerciseLevel ?? .medium

    let gramsPerKg: Double
    switch activityLevel {
    case .low:    gramsPerKg = 1.0
    case .medium: gramsPerKg = 1.2
    case .high:   gramsPerKg = 1.6
    }

    return weight * gramsPerKg
}

func macroTargets(for profile: UserProfile, calorieTarget: Double) -> (protein: Double?, fat: Double, carbs: Double) {

    let proteinG = proteinTarget(for: profile) // optional

    let proteinKcal = (proteinG ?? 0) * 4.0
    let remainingKcal = max(0, calorieTarget - proteinKcal)

    // Simple split: 30% fat, 70% carbs of remaining calories
    let fatKcal = remainingKcal * 0.30
    let carbKcal = remainingKcal * 0.70

    let fatG = fatKcal / 9.0
    let carbG = carbKcal / 4.0

    return (proteinG, fatG, carbG)
}

func microTarget(for nutrient: NutrientType, profile: UserProfile) -> Double? {
    guard let age = profile.age, let gender = profile.gender else {
        // generic adults 19–50 fallback
        return genericAdultMicroTarget(for: nutrient)
    }

    return ageSexSpecificMicroTarget(for: nutrient, age: age, gender: gender)
}

private func ageSexSpecificMicroTarget(for nutrient: NutrientType, age: Int, gender: Gender) -> Double? {
    switch nutrient {
    case .iron:
        if gender == .female && age >= 19 && age <= 50 {
            return 18   // mg, menstruating women
        } else {
            return 8    // mg, adult men and older women
        }

    case .calcium:
        if age < 19 {
            return 1300 // mg teens
        } else if age <= 50 {
            return 1000 // mg adults
        } else {
            return 1200 // mg > 50
        }

    case .vitaminC:
        if gender == .male { return 90 } else { return 75 } // mg

    case .vitaminD:
        return 15 // µg (600 IU) for most adults

    case .vitaminB12:
        return 2.4 // µg

    case .potassium:
        return 3400 // mg typical adult target

    default:
        return genericAdultMicroTarget(for: nutrient)
    }
}

private func genericAdultMicroTarget(for nutrient: NutrientType) -> Double? {
    switch nutrient {
    case .fiber:      return 28
    case .sodium:     return 1500
    case .potassium:  return 3400
    case .calcium:    return 1000
    case .iron:       return 8
    case .vitaminC:   return 90
    case .vitaminD:   return 15
    case .vitaminB12: return 2.4
    default:          return nil
    }
}

// MARK: - Target wrapper used by NutrientType.status

enum NutrientTargetSource {
    case profileSpecific
    case generic
}

struct NutrientTarget {
    let amountPerDay: Double
    let source: NutrientTargetSource
}

struct NutrientRequirements {

    static func dailyTarget(for nutrient: NutrientType, profile: UserProfile) -> NutrientTarget? {

        // 0. If profile is incomplete → always use GENERIC targets
        if !profile.isProfileComplete {
            // A neutral "generic adult" profile just to reuse existing formulas
            let genericProfile = UserProfile(
                age: 30,
                gender: .other,
                height: 175,
                weight: 70,
                exerciseLevel: .medium,
                isLoggedIn: false,
                isPregnant: nil,
                isLactating: nil
            )

            switch nutrient {
            case .calories:
                let kcal = calorieTarget(for: genericProfile)
                return NutrientTarget(amountPerDay: kcal, source: .generic)

            case .protein:
                if let p = proteinTarget(for: genericProfile) {
                    return NutrientTarget(amountPerDay: p, source: .generic)
                }

            case .fat, .carbs:
                let kcal = calorieTarget(for: genericProfile)
                let macros = macroTargets(for: genericProfile, calorieTarget: kcal)
                if nutrient == .fat {
                    return NutrientTarget(amountPerDay: macros.fat, source: .generic)
                } else {
                    return NutrientTarget(amountPerDay: macros.carbs, source: .generic)
                }

            default:
                if let micro = genericAdultMicroTarget(for: nutrient) {
                    return NutrientTarget(amountPerDay: micro, source: .generic)
                } else {
                    return nil
                }
            }
        }

        // 1. Calories: from Mifflin (profile-specific)
        if nutrient == .calories {
            let kcal = calorieTarget(for: profile)
            return NutrientTarget(amountPerDay: kcal, source: .profileSpecific)
        }

        // 2. Protein: per-kg (profile-specific)
        if nutrient == .protein {
            if let p = proteinTarget(for: profile) {
                return NutrientTarget(amountPerDay: p, source: .profileSpecific)
            }
        }

        // 3. Carbs & fat: derived from calories (profile-specific)
        if nutrient == .fat || nutrient == .carbs {
            let kcal = calorieTarget(for: profile)
            let macros = macroTargets(for: profile, calorieTarget: kcal)
            switch nutrient {
            case .fat:
                return NutrientTarget(amountPerDay: macros.fat, source: .profileSpecific)
            case .carbs:
                return NutrientTarget(amountPerDay: macros.carbs, source: .profileSpecific)
            default:
                break
            }
        }

        // 4. Micros: age/sex-based (profile-specific)
        if let micro = microTarget(for: nutrient, profile: profile) {
            return NutrientTarget(amountPerDay: micro, source: .profileSpecific)
        }

        // 5. Fallback generic if everything else fails
        if let generic = genericAdultMicroTarget(for: nutrient) {
            return NutrientTarget(amountPerDay: generic, source: .generic)
        }

        return nil
    }
}
