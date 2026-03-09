import Foundation

extension NutrientBreakdown {
    /// Flattens present (>0) nutrients with display names + units for the UI.
    func nonZeroPairs() -> [NutrientDatum] {
        var out: [NutrientDatum] = []

        func add(_ name: String, _ value: Double?, _ unit: String) {
            if let v = value, v > 0 { out.append(NutrientDatum(name: name, value: v, unit: unit)) }
        }

        // Energy + macros
        add("Calories",      calories, "kcal")
        add("Protein",       protein,  "g")
        add("Carbohydrates", carbs,    "g")
        add("Fats",          fat,      "g")
        add("Fiber",         fiber,    "g")
        add("Choline",       choline,  "mg")

        // Vitamins (units: mg for C/E/B1/B2/B3/B5/B6/B7, µg for A/D/K/B9/B12)
        if let v = vitamins {
            add("Vitamin A", v.vitaminA, "µg")
            add("Vitamin C", v.vitaminC, "mg")
            add("Vitamin D", v.vitaminD, "µg")
            add("Vitamin E", v.vitaminE, "mg")
            add("Vitamin K", v.vitaminK, "µg")
            add("Vitamin B1 (Thiamin)", v.vitaminB1, "mg")
            add("Vitamin B2 (Riboflavin)", v.vitaminB2, "mg")
            add("Vitamin B3 (Niacin)", v.vitaminB3, "mg")
            add("Vitamin B5 (Pantothenic Acid)", v.vitaminB5, "mg")
            add("Vitamin B6", v.vitaminB6, "mg")
            add("Vitamin B7 (Biotin)", v.vitaminB7, "mg")
            add("Vitamin B9 (Folate)", v.vitaminB9, "µg")
            add("Vitamin B12", v.vitaminB12, "µg")
        }

        // Minerals (mg for Ca/Mg/P/K/Na/Cl; µg for others)
        if let m = minerals {
            add("Calcium",     m.calcium,     "mg")
            add("Chloride",    m.chloride,    "mg")
            add("Chromium",    m.chromium,    "µg")
            add("Copper",      m.copper,      "µg")
            add("Fluoride",    m.fluoride,    "µg")
            add("Iodine",      m.iodine,      "µg")
            add("Iron",        m.iron,        "µg")
            add("Magnesium",   m.magnesium,   "mg")
            add("Manganese",   m.manganese,   "µg")
            add("Molybdenum",  m.molybdenum,  "µg")
            add("Phosphorus",  m.phosphorus,  "mg")
            add("Potassium",   m.potassium,   "mg")
            add("Selenium",    m.selenium,    "µg")
            add("Sodium",      m.sodium,      "mg")
            add("Zinc",        m.zinc,        "µg")
        }

        return out
    }
}

/// Helper for combining totals across multiple batches of analysis.
extension NutrientBreakdown {

    /// Returns a new `NutrientBreakdown` that is the sum of `self` and `other`.
    /// - Note: Optionals are treated as 0 when present; if both sides are nil, result stays nil.
    func adding(_ other: NutrientBreakdown) -> NutrientBreakdown {
        var result = self

        // Macros
        result.calories += other.calories
        result.protein  += other.protein
        result.carbs    += other.carbs
        result.fat      += other.fat

        // Simple optionals
        func sumOpt(_ a: Double?, _ b: Double?) -> Double? {
            if a == nil && b == nil { return nil }
            return (a ?? 0) + (b ?? 0)
        }

        result.fiber   = sumOpt(result.fiber,   other.fiber)
        result.choline = sumOpt(result.choline, other.choline)

        // Vitamins
        func mergeVitamins(_ lhs: Vitamins?, _ rhs: Vitamins?) -> Vitamins? {
            if lhs == nil && rhs == nil { return nil }

            var out = lhs ?? Vitamins(
                vitaminA: nil, vitaminC: nil, vitaminD: nil, vitaminE: nil, vitaminK: nil,
                vitaminB1: nil, vitaminB2: nil, vitaminB3: nil, vitaminB5: nil, vitaminB6: nil,
                vitaminB7: nil, vitaminB9: nil, vitaminB12: nil
            )
            let other = rhs ?? Vitamins(
                vitaminA: nil, vitaminC: nil, vitaminD: nil, vitaminE: nil, vitaminK: nil,
                vitaminB1: nil, vitaminB2: nil, vitaminB3: nil, vitaminB5: nil, vitaminB6: nil,
                vitaminB7: nil, vitaminB9: nil, vitaminB12: nil
            )

            out.vitaminA  = sumOpt(out.vitaminA,  other.vitaminA)
            out.vitaminC  = sumOpt(out.vitaminC,  other.vitaminC)
            out.vitaminD  = sumOpt(out.vitaminD,  other.vitaminD)
            out.vitaminE  = sumOpt(out.vitaminE,  other.vitaminE)
            out.vitaminK  = sumOpt(out.vitaminK,  other.vitaminK)
            out.vitaminB1 = sumOpt(out.vitaminB1, other.vitaminB1)
            out.vitaminB2 = sumOpt(out.vitaminB2, other.vitaminB2)
            out.vitaminB3 = sumOpt(out.vitaminB3, other.vitaminB3)
            out.vitaminB5 = sumOpt(out.vitaminB5, other.vitaminB5)
            out.vitaminB6 = sumOpt(out.vitaminB6, other.vitaminB6)
            out.vitaminB7 = sumOpt(out.vitaminB7, other.vitaminB7)
            out.vitaminB9 = sumOpt(out.vitaminB9, other.vitaminB9)
            out.vitaminB12 = sumOpt(out.vitaminB12, other.vitaminB12)

            return out
        }

        // Minerals
        func mergeMinerals(_ lhs: Minerals?, _ rhs: Minerals?) -> Minerals? {
            if lhs == nil && rhs == nil { return nil }

            var out = lhs ?? Minerals(
                calcium: nil, chloride: nil, chromium: nil, copper: nil, fluoride: nil,
                iodine: nil, iron: nil, magnesium: nil, manganese: nil, molybdenum: nil,
                phosphorus: nil, potassium: nil, selenium: nil, sodium: nil, zinc: nil
            )
            let other = rhs ?? Minerals(
                calcium: nil, chloride: nil, chromium: nil, copper: nil, fluoride: nil,
                iodine: nil, iron: nil, magnesium: nil, manganese: nil, molybdenum: nil,
                phosphorus: nil, potassium: nil, selenium: nil, sodium: nil, zinc: nil
            )

            out.calcium     = sumOpt(out.calcium,     other.calcium)
            out.chloride    = sumOpt(out.chloride,    other.chloride)
            out.chromium    = sumOpt(out.chromium,    other.chromium)
            out.copper      = sumOpt(out.copper,      other.copper)
            out.fluoride    = sumOpt(out.fluoride,    other.fluoride)
            out.iodine      = sumOpt(out.iodine,      other.iodine)
            out.iron        = sumOpt(out.iron,        other.iron)
            out.magnesium   = sumOpt(out.magnesium,   other.magnesium)
            out.manganese   = sumOpt(out.manganese,   other.manganese)
            out.molybdenum  = sumOpt(out.molybdenum,  other.molybdenum)
            out.phosphorus  = sumOpt(out.phosphorus,  other.phosphorus)
            out.potassium   = sumOpt(out.potassium,   other.potassium)
            out.selenium    = sumOpt(out.selenium,    other.selenium)
            out.sodium      = sumOpt(out.sodium,      other.sodium)
            out.zinc        = sumOpt(out.zinc,        other.zinc)

            return out
        }

        // Amino acids
        func mergeAminoAcids(_ lhs: AminoAcids?, _ rhs: AminoAcids?) -> AminoAcids? {
            if lhs == nil && rhs == nil { return nil }

            var out = lhs ?? AminoAcids(
                histidine: nil, isoleucine: nil, leucine: nil, lysine: nil,
                methionine: nil, phenylalanine: nil, threonine: nil, tryptophan: nil, valine: nil
            )
            let other = rhs ?? AminoAcids(
                histidine: nil, isoleucine: nil, leucine: nil, lysine: nil,
                methionine: nil, phenylalanine: nil, threonine: nil, tryptophan: nil, valine: nil
            )

            out.histidine     = sumOpt(out.histidine,     other.histidine)
            out.isoleucine    = sumOpt(out.isoleucine,    other.isoleucine)
            out.leucine       = sumOpt(out.leucine,       other.leucine)
            out.lysine        = sumOpt(out.lysine,        other.lysine)
            out.methionine    = sumOpt(out.methionine,    other.methionine)
            out.phenylalanine = sumOpt(out.phenylalanine, other.phenylalanine)
            out.threonine     = sumOpt(out.threonine,     other.threonine)
            out.tryptophan    = sumOpt(out.tryptophan,    other.tryptophan)
            out.valine        = sumOpt(out.valine,        other.valine)

            return out
        }

        // Fatty acids
        func mergeFattyAcids(_ lhs: FattyAcids?, _ rhs: FattyAcids?) -> FattyAcids? {
            if lhs == nil && rhs == nil { return nil }

            var out = lhs ?? FattyAcids(
                omega3_ALA: nil, omega3_EPA: nil, omega3_DHA: nil,
                omega6_LA: nil,  omega6_AA: nil,
                saturated: nil, monounsaturated: nil, polyunsaturated: nil
            )
            let other = rhs ?? FattyAcids(
                omega3_ALA: nil, omega3_EPA: nil, omega3_DHA: nil,
                omega6_LA: nil,  omega6_AA: nil,
                saturated: nil, monounsaturated: nil, polyunsaturated: nil
            )

            out.omega3_ALA      = sumOpt(out.omega3_ALA,      other.omega3_ALA)
            out.omega3_EPA      = sumOpt(out.omega3_EPA,      other.omega3_EPA)
            out.omega3_DHA      = sumOpt(out.omega3_DHA,      other.omega3_DHA)
            out.omega6_LA       = sumOpt(out.omega6_LA,       other.omega6_LA)
            out.omega6_AA       = sumOpt(out.omega6_AA,       other.omega6_AA)
            out.saturated       = sumOpt(out.saturated,       other.saturated)
            out.monounsaturated = sumOpt(out.monounsaturated, other.monounsaturated)
            out.polyunsaturated = sumOpt(out.polyunsaturated, other.polyunsaturated)

            return out
        }

        result.vitamins   = mergeVitamins(result.vitamins,   other.vitamins)
        result.minerals   = mergeMinerals(result.minerals,   other.minerals)
        result.aminoAcids = mergeAminoAcids(result.aminoAcids, other.aminoAcids)
        result.fattyAcids = mergeFattyAcids(result.fattyAcids, other.fattyAcids)

        return result
    }
}
