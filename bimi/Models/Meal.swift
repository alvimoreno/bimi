import Foundation
import SwiftUI

// MARK: - Core Models

struct Meal: Identifiable, Codable {
    let id: UUID
    let imagePath: String
    var nutrients: NutrientBreakdown
    var timestamp: Date
    var comment: String?
    var title: String
    // Stage 3 per-item breakdowns (nutrients per ingredient)
    var items: [IngredientBreakdown]?
    // Stage 2 editable ingredients (as detected from the photo)
    var stage2Items: [Stage2Item]?
    var cameraDistanceMeters: Double?


    init(
        id: UUID = UUID(),
        imagePath: String,
        nutrients: NutrientBreakdown = .init(),
        timestamp: Date = Date(),
        comment: String? = nil,
        title: String = "Meal",
        items: [IngredientBreakdown]? = nil,
        stage2Items: [Stage2Item]? = nil,
        cameraDistanceMeters: Double? = nil
    ) {
        self.id = id
        self.imagePath = imagePath
        self.nutrients = nutrients
        self.timestamp = timestamp
        self.comment = comment
        self.title = title
        self.items = items
        self.stage2Items = stage2Items
        self.cameraDistanceMeters = cameraDistanceMeters
    }
}

// Totals for a meal (now includes optional micronutrients, matching OpenAI JSON)
struct NutrientBreakdown: Codable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    // Common extras
    var fiber: Double?
    var choline: Double?

    // Micronutrient groups (optional sub-structs)
    var vitamins: Vitamins?
    var minerals: Minerals?
    var aminoAcids: AminoAcids?
    var fattyAcids: FattyAcids?

    init(
        calories: Double = 0,
        protein: Double = 0,
        carbs: Double = 0,
        fat: Double = 0,
        fiber: Double? = nil,
        choline: Double? = nil,
        vitamins: Vitamins? = nil,
        minerals: Minerals? = nil,
        aminoAcids: AminoAcids? = nil,
        fattyAcids: FattyAcids? = nil
    ) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.fiber = fiber
        self.choline = choline
        self.vitamins = vitamins
        self.minerals = minerals
        self.aminoAcids = aminoAcids
        self.fattyAcids = fattyAcids
    }

    enum CodingKeys: String, CodingKey {
        case calories
        case protein
        case carbs = "carbohydrates"
        case fat   = "fats"
        case fiber
        case choline
        case vitamins, minerals, aminoAcids, fattyAcids
    }

    struct Vitamins: Codable {
        var vitaminA: Double?
        var vitaminC: Double?
        var vitaminD: Double?
        var vitaminE: Double?
        var vitaminK: Double?
        var vitaminB1: Double?
        var vitaminB2: Double?
        var vitaminB3: Double?
        var vitaminB5: Double?
        var vitaminB6: Double?
        var vitaminB7: Double?
        var vitaminB9: Double?
        var vitaminB12: Double?
    }

    struct Minerals: Codable {
        var calcium: Double?
        var chloride: Double?
        var chromium: Double?
        var copper: Double?
        var fluoride: Double?
        var iodine: Double?
        var iron: Double?
        var magnesium: Double?
        var manganese: Double?
        var molybdenum: Double?
        var phosphorus: Double?
        var potassium: Double?
        var selenium: Double?
        var sodium: Double?
        var zinc: Double?
    }

    struct AminoAcids: Codable {
        var histidine: Double?
        var isoleucine: Double?
        var leucine: Double?
        var lysine: Double?
        var methionine: Double?
        var phenylalanine: Double?
        var threonine: Double?
        var tryptophan: Double?
        var valine: Double?
    }

    struct FattyAcids: Codable {
        var omega3_ALA: Double?
        var omega3_EPA: Double?
        var omega3_DHA: Double?
        var omega6_LA: Double?
        var omega6_AA: Double?
        var saturated: Double?
        var monounsaturated: Double?
        var polyunsaturated: Double?

        enum CodingKeys: String, CodingKey {
            case omega3_ALA = "omega3_ALA"
            case omega3_EPA = "omega3_EPA"
            case omega3_DHA = "omega3_DHA"
            case omega6_LA  = "omega6_LA"
            case omega6_AA  = "omega6_AA"
            case saturated, monounsaturated, polyunsaturated
        }
    }
}

/// Optional: per-ingredient breakdown
struct IngredientBreakdown: Identifiable, Codable {
    let id: UUID
    var name: String
    var nutrients: NutrientBreakdown
    /// Optional quantity in grams for this ingredient
    var quantityGrams: Double?

    init(id: UUID = UUID(), name: String, nutrients: NutrientBreakdown = .init(), quantityGrams: Double? = nil) {
        self.id = id
        self.name = name
        self.nutrients = nutrients
        self.quantityGrams = quantityGrams
    }
}

/// Data structure representing a nutrient datum suitable for UI lists
struct NutrientDatum: Identifiable, Codable {
    let id = UUID()
    let name: String
    let value: Double
    let unit: String
}

/// Which nutrient we’re plotting / summarizing
enum NutrientType: String, CaseIterable, Codable {
    // Macros
    case calories = "Calories"
    case protein  = "Protein"
    case carbs    = "Carbs"
    case fat      = "Fat"

    // High-value micros
    case fiber     = "Fiber"
    case sodium    = "Sodium"
    case potassium = "Potassium"
    case calcium   = "Calcium"
    case iron      = "Iron"
    case vitaminC  = "Vitamin C"
    case vitaminD  = "Vitamin D"
    case vitaminB12 = "Vitamin B12"

    func getUnit() -> String {
        switch self {
        case .calories: return "kcal"
        case .protein, .carbs, .fat, .fiber: return "g"
        case .sodium, .potassium, .calcium, .iron, .vitaminC: return "mg"
        case .vitaminD, .vitaminB12: return "µg"
        }
    }

    func getValue(from meal: Meal) -> Double {
        let n = meal.nutrients
        switch self {
        case .calories:   return n.calories
        case .protein:    return n.protein
        case .carbs:      return n.carbs
        case .fat:        return n.fat
        case .fiber:      return n.fiber ?? 0
        case .sodium:     return n.minerals?.sodium ?? 0
        case .potassium:  return n.minerals?.potassium ?? 0
        case .calcium:    return n.minerals?.calcium ?? 0
        case .iron:       return n.minerals?.iron ?? 0
        case .vitaminC:   return n.vitamins?.vitaminC ?? 0
        case .vitaminD:   return n.vitamins?.vitaminD ?? 0
        case .vitaminB12: return n.vitamins?.vitaminB12 ?? 0
        }
    }

    // Legacy simple thresholds (kept for compatibility)
    func getStatus(value: Double) -> NutrientStatus {
        switch self {
        case .calories:
            if value < 300 { return .low }
            if value > 900 { return .high }
            return .sufficient
        case .protein:
            if value < 15 { return .low }
            if value > 60 { return .high }
            return .sufficient
        case .carbs:
            if value < 20 { return .low }
            if value > 120 { return .high }
            return .sufficient
        case .fat:
            if value < 10 { return .low }
            if value > 40 { return .high }
            return .sufficient
        case .fiber:
            if value < 5 { return .low }
            if value > 15 { return .high }
            return .sufficient
        case .sodium:
            if value < 200 { return .low }
            if value > 800 { return .high }
            return .sufficient
        case .potassium:
            if value < 300 { return .low }
            if value > 1200 { return .high }
            return .sufficient
        case .calcium:
            if value < 100 { return .low }
            if value > 400 { return .high }
            return .sufficient
        case .iron:
            if value < 2 { return .low }
            if value > 10 { return .high }
            return .sufficient
        case .vitaminC:
            if value < 15 { return .low }
            if value > 90 { return .high }
            return .sufficient
        case .vitaminD:
            if value < 2 { return .low }
            if value > 15 { return .high }
            return .sufficient
        case .vitaminB12:
            if value < 0.5 { return .low }
            if value > 4 { return .high }
            return .sufficient
        }
    }
}

enum NutrientStatus: String, Codable {
    case low = "Low"
    case sufficient = "Sufficient"
    case high = "High"

    var color: Color {
        switch self {
        case .low:        return .red
        case .sufficient: return .green
        case .high:       return .orange
        }
    }
}

/// Estimation assumptions struct matching the OpenAIService wire model
struct EstimationAssumptions: Codable {
    var cookingMethods: [String]?
    var addedOils: [String]?
    var spicesHerbs: [String]?
    var saucesDressings: [String]?
    var sidesOrAddOns: [String]?
    var otherNotes: [String]?
    var portionEstimation: String?

    init(
        cookingMethods: [String]? = nil,
        addedOils: [String]? = nil,
        spicesHerbs: [String]? = nil,
        saucesDressings: [String]? = nil,
        sidesOrAddOns: [String]? = nil,
        otherNotes: [String]? = nil,
        portionEstimation: String? = nil
    ) {
        self.cookingMethods = cookingMethods
        self.addedOils = addedOils
        self.spicesHerbs = spicesHerbs
        self.saucesDressings = saucesDressings
        self.sidesOrAddOns = sidesOrAddOns
        self.otherNotes = otherNotes
        self.portionEstimation = portionEstimation
    }
}


// MARK: - Macro vs micro classification + per-user status (for Insights)

extension NutrientType {

    /// Nutrients where the “per day” pattern is most important (macros).
    var isMacroLike: Bool {
        switch self {
        case .calories, .protein, .carbs, .fat, .fiber:
            return true
        default:
            return false
        }
    }

    /// Classify a *daily* intake of this nutrient vs its daily target.
    /// `value` is interpreted as "per-day" (or daily average) for the selected period.
    func status(value: Double, profile: UserProfile) -> NutrientStatus {
        guard let targetInfo = NutrientRequirements.dailyTarget(for: self, profile: profile) else {
            return .sufficient
        }

        let t = targetInfo.amountPerDay
        guard t > 0 else { return .sufficient }

        let pct = value / t

        switch self {
        // Energy / macros: we care more about being near target
        case .calories, .carbs, .fat:
            if pct < 0.8 { return .low }
            if pct > 1.2 { return .high }
            return .sufficient

        case .protein, .fiber:
            // Slightly more tolerant on the high side
            if pct < 0.9 { return .low }
            if pct > 1.6 { return .high }
            return .sufficient

        // Micros: more flexible, judged on average over several days
        default:
            if pct < 0.6 { return .low }      // consistently low intake
            if pct > 1.5 { return .high }     // consistently far above
            return .sufficient
        }
    }
}
