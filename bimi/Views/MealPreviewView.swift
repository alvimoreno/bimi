import Foundation
import SwiftUI
import UIKit
import Photos

// MARK: - MealPreviewView
// Supports two modes:
// 1) Analyze mode -> init(image:)
// 2) Display saved meal -> init(meal:)
struct MealPreviewView: View {
    let image: UIImage?
    let meal: Meal?
    let initialCameraDistanceMeters: Double?
    let initialCameraFOVDegrees: Double?

    // Analyze mode
    init(
        image: UIImage,
        cameraDistanceMeters: Double? = nil,
        cameraFOVDegrees: Double? = nil
    ) {
        self.image = image
        self.meal = nil
        self.initialCameraDistanceMeters = cameraDistanceMeters
        self.initialCameraFOVDegrees = cameraFOVDegrees
    }

    // Display mode
    init(meal: Meal) {
        self.image = nil
        self.meal = meal
        self.initialCameraDistanceMeters = meal.cameraDistanceMeters
        self.initialCameraFOVDegrees = nil
    }

    // MARK: - Common UI state
    @State private var comment: String = ""
    @State private var mealDate: Date = Date()
    @State private var mealTitle: String = ""
    @State private var displayImage: UIImage? = nil

    @AppStorage("savePhotosToRoll") private var savePhotosToRoll: Bool = false

    @State private var showError = false
    @State private var errorMessage = ""
    @State private var selectedItem: IngredientBreakdown?

    @Environment(\.presentationMode) var presentationMode
    @ObservedObject private var dataManager = DataManager.shared

    // MARK: - Stage 1 (Quick ID)
    @State private var quickTitle: String? = nil
    @State private var quickIngredients: [String] = []
    @State private var isStage1Loading: Bool = false

    // MARK: - Stage 2 (Editable ingredient list)
    @State private var stage2Items: [Stage2Item] = []

    // MARK: - Stage 3 (Nutrition)
    @State private var totals: NutrientBreakdown? = nil
    @State private var items: [IngredientBreakdown] = []
    @State private var assumptions: EstimationAssumptions? = nil

    @State private var nutritionTask: Task<Void, Never>? = nil
    @State private var isAnalyzing: Bool = false

    // Persistent status text at the bottom
    @State private var analysisStatus: String = "Ready"
    
    @State private var isShowingShareSheet = false


    // MARK: - View Body
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {

                        // MARK: Image preview
                        if let ui = displayImage {
                            SwiftUI.Image(uiImage: ui)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 280)
                                .cornerRadius(12)
                                .padding(.horizontal)
                        }

                        // MARK: Global status row (analyze mode only)
                        if meal == nil {
                            if isStage1Loading {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                    Text("Identifying your meal…")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                                .padding(.horizontal)
                            } else if isAnalyzing {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                    Text("Analyzing nutrients…")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                                .padding(.horizontal)
                            }
                        }

                        // MARK: Quick result card (Stage 1 – analyze mode only)
                        if meal == nil, let quickTitle = quickTitle {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    SwiftUI.Image(systemName: "sparkles")
                                        .foregroundColor(.yellow)
                                    Text("Quick ID")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }

                                Text(quickTitle)
                                    .font(.headline)

                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(10)
                            .ghostPulse(isAnalyzing)
                            .padding(.horizontal)
                        }

                        // MARK: Comment + Title
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                SwiftUI.Image(systemName: "text.quote")
                                    .foregroundColor(.secondary)
                                Text(mealTitle.isEmpty ? "Meal" : mealTitle)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemBackground))
                            .cornerRadius(8)

                            TextField("Notes (optional)", text: $comment, axis: .vertical)
                                .lineLimit(1...3)
                                .textFieldStyle(.roundedBorder)

                            DatePicker("When did you have this?",
                                       selection: $mealDate,
                                       displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden()
                                .onChange(of: mealDate) { _ in
                                    saveEditsForExistingMeal(trigger: "dateChanged")
                                }
                        }
                        .padding(.horizontal)

                        // MARK: Analyze button (analyze mode only)
                        if meal == nil {
                            Button(action: analyzeAndSave) {
                                HStack {
                                    if isStage1Loading || isAnalyzing {
                                        ProgressView().scaleEffect(0.9)
                                    }
                                    SwiftUI.Image(systemName: "wand.and.stars")
                                    Text(buttonTitle)
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background((isStage1Loading || isAnalyzing) ? Color.gray : Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(12)
                            }
                            .disabled(isStage1Loading || isAnalyzing)
                            .padding(.horizontal)
                        }

                        // MARK: Sections
                        VStack(alignment: .leading, spacing: 12) {

                            if let _ = meal {
                                // DISPLAY MODE (existing meal)
                                // Stage 2 editable ingredients if we have them stored
                                        if !stage2Items.isEmpty {
                                            Stage2IngredientsSection(
                                                items: $stage2Items,
                                                onItemsChanged: {
                                                    onStage2ItemsChanged()
                                                }
                                            )
                                        }

                                        if let totals = totals {
                                            NutrientList(data: totals.nonZeroPairs(), ghost: false)
                                        }

                                        if let assumptions = assumptions {
                                            AssumptionsSection(assumptions: assumptions, ghost: false)
                                        }

                                        IngredientsSection(
                                            items: items,
                                            onTap: { item in selectedItem = item },
                                            ghost: false,
                                            isAnalyzing: false
                                        )

                                    } else {
                                // ANALYZE MODE

                                // Stage 2 editable ingredients
                                if !stage2Items.isEmpty {
                                    Stage2IngredientsSection(
                                        items: $stage2Items,
                                        onItemsChanged: {
                                            onStage2ItemsChanged()
                                        }
                                    )
                                }

                                // Stage 3 outputs
                                if let totals = totals {
                                    NutrientList(
                                        data: totals.nonZeroPairs(),
                                        ghost: false
                                    )
                                }

                                if let assumptions = assumptions {
                                    AssumptionsSection(
                                        assumptions: assumptions,
                                        ghost: false
                                    )
                                }

                                // 👇 Per-ingredient breakdown also visible in dynamic flow
                                if !items.isEmpty {
                                    IngredientsSection(
                                        items: items,
                                        onTap: { item in selectedItem = item },
                                        ghost: false,
                                        isAnalyzing: isAnalyzing
                                    )
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.vertical, 16)
                }

                // MARK: Bottom status bar (always visible)
                HStack {
                    Text(analysisStatus)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle(meal != nil ? "Meal" : "Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        saveEditsForExistingMeal(trigger: "close")
                        nutritionTask?.cancel()
                        presentationMode.wrappedValue.dismiss()
                    }
                }

                // 📤 NEW: share icon in static meal mode
                ToolbarItem(placement: .primaryAction) {
                    if meal != nil {
                        Button {
                            isShowingShareSheet = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .sheet(isPresented: $isShowingShareSheet) {
                if let meal = meal {
                    MealShareSheet(meal: meal, image: displayImage)
                }
            }

            .onAppear(perform: loadInitialState)
            .alert("Oops", isPresented: $showError) {
                Button("OK", role: .cancel) {}
            } message: { Text(errorMessage) }
            .sheet(item: $selectedItem) { item in
                IngredientDetailSheet(item: item)
            }
        }
    }

    private var buttonTitle: String {
        if isStage1Loading { return "Identifying…" }
        if isAnalyzing { return "Analyzing…" }
        return "Analyze & Save"
    }

    // MARK: - Logic

    private func loadInitialState() {
        if let meal = meal {
            // Display mode
            mealTitle = meal.title
            comment = meal.comment ?? ""
            mealDate = meal.timestamp
            totals = meal.nutrients
            items = meal.items ?? []
            stage2Items = meal.stage2Items ?? []
            // If later you store assumptions in Meal, wire them here.
            displayImage = loadImageFromPath(meal.imagePath) ?? UIImage(systemName: "photo")

            quickTitle = nil
            quickIngredients = []
            isStage1Loading = false
            isAnalyzing = false
            analysisStatus = "Viewing saved meal"
            nutritionTask = nil
        } else {
            // Analyze mode
            displayImage = image
            quickTitle = nil
            quickIngredients = []
            stage2Items = []
            totals = nil
            items = []
            assumptions = nil
            isStage1Loading = false
            isAnalyzing = false
            analysisStatus = "Ready"
            nutritionTask = nil
        }
    }

    private func analyzeAndSave() {
        guard let baseImage = displayImage else { return }

        // Reset
        totals = nil
        items = []
        assumptions = nil
        quickTitle = nil
        quickIngredients = []
        stage2Items = []
        analysisStatus = "Starting analysis…"

        nutritionTask?.cancel()
        nutritionTask = nil

        let commentOrNil = comment.isEmpty ? nil : comment
        let resizedImage = baseImage.resize(toWidth: 512)

        isStage1Loading = true
        isAnalyzing = false

        Task {
            async let s1 = OpenAIService.shared.identifyMealQuickly(
                image: resizedImage,
                comment: commentOrNil
            )

            async let s2 = OpenAIService.shared.computeItemsConfidenceAndPortions(
                image: resizedImage,
                distanceMeters: initialCameraDistanceMeters,
                fovDegrees: initialCameraFOVDegrees,
                comment: commentOrNil
            )

            do {
                let stage1Result = try await s1
                let stage2Result = try await s2

                await MainActor.run {
                    // Stage 1
                    isStage1Loading = false
                    quickTitle = stage1Result.title
                    if mealTitle.isEmpty {
                        mealTitle = stage1Result.title
                    }
                    quickIngredients = stage1Result.ingredients

                    // Stage 2
                    stage2Items = stage2Result

                    analysisStatus = "Ingredients estimated (Stage 2). Computing nutrients…"

                    // Start Stage 3 now that Stage 2 is ready
                    startOrRestartStage3FromStage2()
                }

            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    showError = true
                    isStage1Loading = false
                    isAnalyzing = false
                    analysisStatus = "Analysis failed."
                }
            }
        }
    }

    private func onStage2ItemsChanged() {
        analysisStatus = "Ingredients updated. Recomputing nutrients…"
        startOrRestartStage3FromStage2()
    }

    private func saveImageToCameraRoll(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        }
    }

    private func saveMealWithoutDismiss() {
        guard let totals = totals, let baseImage = displayImage else { return }
        let resizedImage = baseImage.resize(toWidth: 1024)
        let imagePath = saveImageToDocuments(resizedImage)
        let meal = Meal(
            imagePath: imagePath,
            nutrients: totals,
            timestamp: mealDate,
            comment: comment.isEmpty ? nil : comment,
            title: mealTitle.isEmpty ? "Meal" : mealTitle,
            items: items.isEmpty ? nil : items,
            stage2Items: stage2Items.isEmpty ? nil : stage2Items,
            cameraDistanceMeters: initialCameraDistanceMeters
        )
        dataManager.saveMeal(meal)

        self.totals = meal.nutrients
        self.items = meal.items ?? []
        self.stage2Items = meal.stage2Items ?? []
        self.mealTitle = meal.title
        self.comment = meal.comment ?? ""
        self.mealDate = meal.timestamp
    }

    private func saveEditsForExistingMeal(trigger: String) {
        guard let original = meal else { return }

        dataManager.updateMeal(id: original.id) { m in
            if let newTotals = totals { m.nutrients = newTotals }
            if !items.isEmpty { m.items = items }
            if !stage2Items.isEmpty { m.stage2Items = stage2Items }
            m.timestamp = mealDate
            m.comment = comment.isEmpty ? nil : comment
            m.title = mealTitle.isEmpty ? "Meal" : mealTitle
        }
        print("✅ Persisted edits for meal via \(trigger)")
    }


    /// Start or restart Stage 3 (nutrition) using the current Stage 2 items.
    /// Runs Stage 3 in batches of 3 ingredients to reduce timeouts and
    /// stream partial results into the UI.
    private func startOrRestartStage3FromStage2() {
        guard !stage2Items.isEmpty else {
            analysisStatus = "No ingredients available for nutrient analysis."
            return
        }

        // Cancel any running nutrition analysis
        nutritionTask?.cancel()

        let itemsSnapshot = stage2Items           // capture current ingredients
        let commentSnapshot = comment.isEmpty ? nil : comment
        let isNewMeal = (meal == nil)

        isAnalyzing = true
        analysisStatus = "Computing nutrients (Stage 3)…"

        nutritionTask = Task {
            let batchSize = 3
            let totalCount = itemsSnapshot.count
            let totalBatches = (totalCount + batchSize - 1) / batchSize

            var runningTotals = NutrientBreakdown()       // starts at 0
            var runningItems: [IngredientBreakdown] = []  // aggregated per-ingredient breakdowns
            var assumptionsOut: EstimationAssumptions? = nil

            do {
                for batchIndex in 0..<totalBatches {
                    if Task.isCancelled { return }

                    let start = batchIndex * batchSize
                    let end = min(start + batchSize, totalCount)
                    let batch = Array(itemsSnapshot[start..<end])

                    // Call Stage 3 for this batch
                    let (batchTotals, batchItems, batchAssumptions) =
                        try await OpenAIService.shared.analyzeNutritionFromIngredients(
                            items: batch,
                            comment: commentSnapshot
                        )

                    if Task.isCancelled { return }

                    // Merge into running totals + items
                    runningTotals = runningTotals.adding(batchTotals)
                    runningItems.append(contentsOf: batchItems)
                    if assumptionsOut == nil {
                        assumptionsOut = batchAssumptions
                    }

                    let processedCount = end
                    let batchNumber = batchIndex + 1

                    await MainActor.run {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            self.totals = runningTotals
                            self.items = runningItems
                        }
                        self.assumptions = assumptionsOut

                        if processedCount < totalCount {
                            self.isAnalyzing = true
                            self.analysisStatus =
                                "Computing nutrients (Stage 3)… batch \(batchNumber) of \(totalBatches) – \(processedCount)/\(totalCount) ingredients"
                        } else {
                            self.isAnalyzing = false
                            self.analysisStatus = "Analysis complete."
                        }
                    }
                }

                // Persist after all batches are done
                await MainActor.run {
                    if isNewMeal {
                        self.saveMealWithoutDismiss()

                        if savePhotosToRoll, let original = self.displayImage {
                            self.saveImageToCameraRoll(original)
                        }
                    } else {
                        self.saveEditsForExistingMeal(trigger: "stage3RecomputedFromStage2")
                    }
                }

            } catch {
                if Task.isCancelled { return }
                await MainActor.run {
                    self.isAnalyzing = false
                    self.analysisStatus = "Nutrient analysis failed."
                    self.errorMessage = error.localizedDescription
                    self.showError = true
                }
            }
        }
    }


    // MARK: - Image I/O

    private func saveImageToDocuments(_ image: UIImage) -> String {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return "" }
        let filename = "\(UUID().uuidString).jpg"
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent(filename)
        do {
            try data.write(to: url, options: .atomic)
            return url.path
        } catch {
            print("⚠️ Failed to write image:", error)
            return url.path
        }
    }

    private func loadImageFromPath(_ path: String) -> UIImage? {
        if path.hasPrefix("/") {
            return UIImage(contentsOfFile: path)
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let full = docs.appendingPathComponent(path).path
            return UIImage(contentsOfFile: full)
        }
    }
}

// MARK: - Stage 2 Ingredients Section (editable list with confidence & portions)
struct Stage2IngredientsSection: View {
    @Binding var items: [Stage2Item]
    var onItemsChanged: () -> Void

    @State private var otherText: [UUID: String] = [:]
    @State private var isAdding: Bool = false
    @State private var newName: String = ""
    @State private var newQuantity: String = ""

    // Quantity editor sheet
    @State private var quantityEditorItem: Stage2Item? = nil
    @State private var quantityEditorText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Detected ingredients")
                .font(.headline)

            if items.isEmpty {
                Text("No ingredients detected yet.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            } else {
                ForEach(items) { item in
                    ingredientRow(for: item)
                }
            }

            addIngredientRow
        }
        .sheet(item: $quantityEditorItem) { item in
            NavigationView {
                Form {
                    Section(header: Text("Ingredient")) {
                        Text(item.name)
                    }

                    Section(header: Text("Quantity (grams)")) {
                        TextField("e.g. 80", text: $quantityEditorText)
                            .keyboardType(.decimalPad)
                    }
                }
                .navigationTitle("Edit quantity")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            quantityEditorItem = nil
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            saveEditedQuantity(for: item)
                        }
                    }
                }
            }
        }
    }

    private func ingredientRow(for item: Stage2Item) -> some View {
        let binding = binding(for: item)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(binding.wrappedValue.name)
                    .font(.body)

                Spacer()

                Button {
                    editQuantity(of: item)
                } label: {
                    Text(quantityLabel(for: binding.wrappedValue))
                        .font(.caption)
                        .monospacedDigit()
                        .padding(6)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(6)
                }

                Text("\(binding.wrappedValue.confidence)%")
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(confidenceColor(binding.wrappedValue.confidence).opacity(0.15))
                    .foregroundColor(confidenceColor(binding.wrappedValue.confidence))
                    .cornerRadius(6)
                
                Button {
                                delete(item)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        
            }

    
            if binding.wrappedValue.isLowConfidence {
                Button {
                    toggleAlternatives(for: item)
                } label: {
                    Text("Not correct?")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            if binding.wrappedValue.showAlternatives {
                alternativesBlock(for: item, binding: binding)
            }

            Divider().opacity(0.15)
        }
        .padding(.vertical, 4)
    }

    private func alternativesBlock(for item: Stage2Item, binding: Binding<Stage2Item>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !binding.wrappedValue.alternatives.isEmpty {
                Text("Alternatives")
                    .font(.caption)
                    .foregroundColor(.secondary)

                WrapHStack(spacing: 6) {
                    ForEach(binding.wrappedValue.alternatives, id: \.self) { alt in
                        Button {
                            useAlternative(alt, for: item)
                        } label: {
                            Text(alt)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(.secondarySystemBackground))
                                .cornerRadius(8)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text("Other:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                TextField("Type ingredient", text: Binding(
                    get: { otherText[item.id] ?? "" },
                    set: { otherText[item.id] = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.caption)

                Button {
                    useOther(for: item)
                } label: {
                    Text("Use")
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(8)
                }
            }
        }
        .padding(8)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(8)
    }

    private var addIngredientRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation {
                    isAdding.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: "plus.circle.fill")
                    Text("Add food item")
                    Spacer()
                }
            }

            if isAdding {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Ingredient name", text: $newName)
                        .textFieldStyle(.roundedBorder)

                    TextField("Quantity (g)", text: $newQuantity)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        Spacer()
                        Button("Cancel") {
                            withAnimation {
                                isAdding = false
                                newName = ""
                                newQuantity = ""
                            }
                        }
                        Button("Add") {
                            addIngredient()
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .font(.caption)
                }
                .padding(8)
                .background(Color(.secondarySystemBackground))
                .cornerRadius(8)
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func delete(_ item: Stage2Item) {
        items.removeAll { $0.id == item.id }
        onItemsChanged()
    }

    private func editQuantity(of item: Stage2Item) {
        quantityEditorItem = item
        if let g = item.portionGrams {
            quantityEditorText = String(format: "%.0f", g)
        } else {
            quantityEditorText = ""
        }
    }

    private func saveEditedQuantity(for item: Stage2Item) {
        let trimmed = quantityEditorText.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        let value = Double(normalized)

        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].portionGrams = value
            onItemsChanged()
        }

        quantityEditorItem = nil
    }

    private func useAlternative(_ alt: String, for item: Stage2Item) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].name = alt
            items[index].confidence = max(items[index].confidence, 70)
            items[index].alternatives = []
            items[index].showAlternatives = false
            onItemsChanged()
        }
    }

    private func useOther(for item: Stage2Item) {
        guard let text = otherText[item.id]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty
        else { return }

        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].name = text
            items[index].confidence = 100
            items[index].alternatives = []
            items[index].showAlternatives = false
            otherText[item.id] = ""
            onItemsChanged()
        }
    }

    private func addIngredient() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let grams = Double(
            newQuantity
                .replacingOccurrences(of: ",", with: ".")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let newItem = Stage2Item(
            name: name,
            confidence: 100,
            portionGrams: grams,
            alternatives: []
        )

        items.append(newItem)
        onItemsChanged()

        withAnimation {
            newName = ""
            newQuantity = ""
            isAdding = false
        }
    }

    private func toggleAlternatives(for item: Stage2Item) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].showAlternatives.toggle()
        }
    }

    // MARK: - Helpers

    private func binding(for item: Stage2Item) -> Binding<Stage2Item> {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else {
            return .constant(item)
        }
        return $items[index]
    }

    private func quantityLabel(for item: Stage2Item) -> String {
        if let g = item.portionGrams {
            return String(format: "%.0f g", g)
        } else {
            return "Set g"
        }
    }

    private func confidenceColor(_ value: Int) -> Color {
        switch value {
        case ..<50: return .red
        case 50..<75: return .orange
        default: return .green
        }
    }
}

// MARK: - WrapHStack helper

struct WrapHStack<Content: View>: View {
    let spacing: CGFloat
    let content: () -> Content

    init(spacing: CGFloat = 6, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        HStack(spacing: spacing) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Ingredient Detail Sheet
private struct IngredientDetailSheet: View {
    let item: IngredientBreakdown
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        SwiftUI.Image(systemName: "leaf.fill")
                        Text(item.name).font(.title3).fontWeight(.semibold)
                    }
                    if let q = item.quantityGrams, q > 0 {
                        Text(String(format: "Estimated amount: %.0f g", q))
                            .foregroundColor(.secondary)
                    }
                    NutrientList(data: item.nutrients.nonZeroPairs())
                }
                .padding()
            }
            .navigationTitle("Ingredient")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Nutrient List (with placeholder mode)
private struct NutrientList: View {
    let data: [NutrientDatum]
    var ghost: Bool = false

    private var rows: [NutrientDatum] {
        data.isEmpty ? Self.placeholder : data
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows) { d in
                HStack {
                    Text(d.name).foregroundColor(.secondary)
                        .ghostPulse(ghost && data.isEmpty)
                    Spacer()
                    Text(data.isEmpty ? "—" : Self.valueString(d))
                        .font(.body.monospacedDigit())
                        .ghostPulse(ghost && data.isEmpty)
                }
                .padding(.vertical, 6)
                Divider().opacity(0.2)
            }
        }
    }

    static func valueString(_ d: NutrientDatum) -> String {
        let unit = d.unit.lowercased()
        if unit.contains("kcal") { return String(format: "%.0f %@", d.value, d.unit) }
        if unit == "g" { return String(format: d.value >= 1 ? "%.1f g" : "%.0f g", d.value) }
        if unit == "mg" { return String(format: d.value >= 1 ? "%.0f mg" : "%.1f mg", d.value) }
        if unit.contains("µg") || unit.contains("ug") { return String(format: "%.0f µg", d.value) }
        return String(format: "%.2f %@", d.value, d.unit)
    }

    static let placeholder: [NutrientDatum] = [
        NutrientDatum(name: "Calories", value: 0, unit: "kcal"),
        NutrientDatum(name: "Protein", value: 0, unit: "g"),
        NutrientDatum(name: "Carbohydrates", value: 0, unit: "g"),
        NutrientDatum(name: "Fats", value: 0, unit: "g")
    ]
}

// MARK: - Assumptions Section
private struct AssumptionsSection: View {
    let assumptions: EstimationAssumptions?
    var ghost: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Assumptions").font(.headline)
                .ghostPulse(ghost && assumptions == nil)

            VStack(spacing: 8) {
                if let a = assumptions {
                    if let v = a.cookingMethods, !v.isEmpty { row("Cooking", v.joined(separator: ", ")) }
                    if let v = a.addedOils, !v.isEmpty { row("Oils", v.joined(separator: ", ")) }
                    if let v = a.spicesHerbs, !v.isEmpty { row("Spices/Herbs", v.joined(separator: ", ")) }
                    if let v = a.saucesDressings, !v.isEmpty { row("Sauces", v.joined(separator: ", ")) }
                    if let v = a.sidesOrAddOns, !v.isEmpty { row("Add-ons", v.joined(separator: ", ")) }
                    if let v = a.portionEstimation, !v.isEmpty { row("Portion", v) }
                    if let v = a.otherNotes, !v.isEmpty { row("Other", v.joined(separator: ", ")) }
                } else {
                    ForEach(["Cooking", "Oils", "Spices/Herbs", "Sauces", "Add-ons", "Portion"], id: \.self) { label in
                        row(label, "—", ghost: ghost)
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ text: String, ghost: Bool = false) -> some View {
        VStack {
            HStack(alignment: .top) {
                Text(label).foregroundColor(.secondary)
                    .ghostPulse(ghost)
                Spacer(minLength: 16)
                Text(text).multilineTextAlignment(.trailing)
                    .ghostPulse(ghost)
            }
            Divider().opacity(0.2)
        }
    }
}

// MARK: - Ingredients Section (read-only per-ingredient breakdown)
struct IngredientsSection: View {
    let items: [IngredientBreakdown]
    var onTap: (IngredientBreakdown) -> Void
    var ghost: Bool = false
    var isAnalyzing: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Food Items")
                .font(.headline)
                .ghostPulse(ghost)

            if isAnalyzing {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.7)
                    Text("Analysis in progress – ingredient details may change.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if items.isEmpty {
                ForEach(0..<3, id: \.self) { idx in
                    HStack {
                        SwiftUI.Image(systemName: "leaf.fill")
                            .foregroundColor(.green)
                            .ghostPulse(ghost)
                        Text("Ingredient \(idx + 1)")
                            .ghostPulse(ghost)
                        Spacer()
                        SwiftUI.Image(systemName: "chevron.right")
                            .foregroundColor(.secondary)
                            .ghostPulse(ghost)
                    }
                    .padding(.vertical, 6)
                    Divider().opacity(0.2)
                }
            } else {
                ForEach(items) { item in
                    Button { onTap(item) } label: {
                        HStack {
                            SwiftUI.Image(systemName: "leaf.fill")
                                .foregroundColor(.green)
                            Text(item.name)
                            Spacer()
                            SwiftUI.Image(systemName: "chevron.right")
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                    .disabled(isAnalyzing)
                    .opacity(isAnalyzing ? 0.5 : 1.0)

                    Divider().opacity(0.2)
                }
            }
        }
    }
}

// MARK: - Ghost Pulse Modifier
private struct GhostPulse: ViewModifier {
    var active: Bool
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .opacity(active ? (pulse ? 0.1 : 0.9) : 1)
            .onAppear { if active { startPulse() } }
            .onChange(of: active) { newValue in
                if newValue { startPulse() } else { pulse = false }
            }
    }

    private func startPulse() {
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            pulse.toggle()
        }
    }
}

private extension View {
    func ghostPulse(_ active: Bool) -> some View {
        self.modifier(GhostPulse(active: active))
    }
}

// MARK: - Image Resizing Helper
extension UIImage {
    func resize(toWidth width: CGFloat) -> UIImage {
        guard size.width > 0 else { return self }
        let scale = width / size.width
        let newSize = CGSize(width: width, height: max(size.height * scale, 1))
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        draw(in: CGRect(origin: .zero, size: newSize))
        let img = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return img ?? self
    }

    /// Crop the image to match the device screen aspect ratio (center-crop),
    /// so it matches what the user saw in the viewfinder.
    func croppedToScreenAspect() -> UIImage {
        let screenSize = UIScreen.main.bounds.size
        let targetAspect = screenSize.width / screenSize.height

        let imageWidth = size.width
        let imageHeight = size.height
        guard imageWidth > 0, imageHeight > 0 else { return self }

        let imageAspect = imageWidth / imageHeight
        var cropRect: CGRect

        if imageAspect > targetAspect {
            // Image is wider than screen → crop sides
            let newWidth = imageHeight * targetAspect
            let x = (imageWidth - newWidth) / 2.0
            cropRect = CGRect(x: x, y: 0, width: newWidth, height: imageHeight)
        } else {
            // Image is taller than screen → crop top/bottom
            let newHeight = imageWidth / targetAspect
            let y = (imageHeight - newHeight) / 2.0
            cropRect = CGRect(x: 0, y: y, width: imageWidth, height: newHeight)
        }

        guard let cg = self.cgImage?.cropping(to: cropRect) else { return self }
        return UIImage(cgImage: cg, scale: scale, orientation: imageOrientation)
    }
}
