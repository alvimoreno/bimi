//
//  SourcesView.swift
//  bimi
//
//  Created by Alvi Moreno on 16/12/2025.
//

import SwiftUI

/// Central place where we list scientific / public-health sources
/// used for BMI, nutrient targets and general nutrition guidance.
/// This is mainly here to satisfy App Store guideline 1.4.1 and
/// to give users transparency about where the numbers come from.
struct SourcesView: View {

    var body: some View {
        List {
            disclaimerSection
            bmiSection
            energyAndMacrosSection
            micronutrientsSection
            generalNutritionSection
            aiLimitationsSection
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Sources & References")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Sections

    private var disclaimerSection: some View {
        Section("Important") {
            Text("""
            Bimi is a general wellness and educational app. It does not provide medical advice, diagnosis or treatment. Always talk to a doctor or registered dietitian before making medical decisions.
            """)
            .font(.footnote)
        }
    }

    private var bmiSection: some View {
        Section("BMI & Body Metrics") {
            Text("Body Mass Index (BMI) formula follows widely used clinical references.")
                .font(.footnote)

            Link("World Health Organization – BMI and classification",
                 destination: URL(string: "https://www.who.int/news-room/fact-sheets/detail/obesity-and-overweight")!)

            Link("CDC – About Adult BMI",
                 destination: URL(string: "https://www.cdc.gov/healthyweight/assessing/bmi/adult_bmi/index.html")!)
        }
    }

    private var energyAndMacrosSection: some View {
        Section("Energy & Macronutrient Targets") {
            Text("""
            Calorie estimates are based on standard resting energy expenditure equations combined with activity factors. Macronutrient ranges are derived from widely used dietary reference values.
            """)
            .font(.footnote)

            Link("Mifflin MD, St Jeor ST et al. – Resting energy expenditure equation",
                 destination: URL(string: "https://pubmed.ncbi.nlm.nih.gov/2305711/")!)

            Link("Institute of Medicine – Dietary Reference Intakes for Energy & Macronutrients",
                 destination: URL(string: "https://www.ncbi.nlm.nih.gov/books/NBK56068/")!)
        }
    }

    private var micronutrientsSection: some View {
        Section("Micronutrient Reference Values") {
            Text("""
            Daily and weekly micro-nutrient targets are drawn from established dietary reference intake tables for generally healthy adults.
            """)
            .font(.footnote)

            Link("NIH Office of Dietary Supplements – Dietary Reference Intakes",
                 destination: URL(string: "https://ods.od.nih.gov/HealthInformation/dietary_reference_intakes.aspx")!)

            Link("European Food Safety Authority (EFSA) – Dietary Reference Values",
                 destination: URL(string: "https://www.efsa.europa.eu/en/topics/topic/dietary-reference-values")!)
        }
    }

    private var generalNutritionSection: some View {
        Section("General Nutrition Guidance") {
            Text("""
            Broader guidance on balanced eating patterns is informed by major public-health nutrition guidelines.
            """)
            .font(.footnote)

            Link("WHO – Healthy diet",
                 destination: URL(string: "https://www.who.int/news-room/fact-sheets/detail/healthy-diet")!)

            Link("USDA – Dietary Guidelines for Americans",
                 destination: URL(string: "https://www.dietaryguidelines.gov/")!)
        }
    }

    private var aiLimitationsSection: some View {
        Section("About AI-Generated Estimates") {
            Text("Nutrient values in Bimi are estimates based on typical food composition data and may differ from actual lab measurements. Portions, ingredients and cooking methods are inferred and can be wrong. Do not use Bimi to manage medical conditions without professional guidance. AI can make mistakes. Always check with a doctor before making medical decisions.")
            .font(.footnote)
        }
    }
}

#Preview {
    NavigationStack {
        SourcesView()
    }
}
