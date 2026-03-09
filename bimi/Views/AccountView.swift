import SwiftUI

struct AccountView: View {
    @ObservedObject private var dataManager = DataManager.shared

    /// When AccountView is shown from Camera onboarding, pass false.
    let showSettingsButton: Bool

    init(
        showSettingsButton: Bool = true
    )  {
        self.showSettingsButton = showSettingsButton
    }

    // Form fields
    @State private var ageText: String = ""
    @State private var selectedGender: Gender = .male
    @State private var heightText: String = ""
    @State private var weightText: String = ""
    @State private var selectedExerciseLevel: ExerciseLevel = .medium

    // UI state
    @State private var showSavedToast = false
    @FocusState private var focusedField: Field?

    // BMI state
    @State private var calculatedBMI: Double?

    enum Field { case age, height, weight }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {

                // Profile card
                VStack(alignment: .leading, spacing: 14) {
                    // Age
                    LabeledContent("Age") {
                        TextField("e.g. 22", text: $ageText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 160)
                            .focused($focusedField, equals: .age)
                    }

                    // Sex
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Gender").font(.headline)
                        Picker("Gender", selection: $selectedGender) {
                            ForEach(Gender.allCases, id: \.self) { gender in
                                Text(gender.rawValue).tag(gender)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // Height
                    LabeledContent("Height (cm)") {
                        TextField("e.g. 170", text: $heightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 160)
                            .focused($focusedField, equals: .height)
                            .submitLabel(.done)
                    }

                    // Weight
                    LabeledContent("Weight (kg)") {
                        TextField("e.g. 65.5", text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 160)
                            .focused($focusedField, equals: .weight)
                            .submitLabel(.done)
                    }

                    // Exercise Level
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Exercise Level").font(.headline)
                        Picker("Exercise Level", selection: $selectedExerciseLevel) {
                            ForEach(ExerciseLevel.allCases, id: \.self) { level in
                                Text(level.rawValue).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                // Save button
                Button(action: {
                    saveProfile()
                    focusedField = nil

                    withAnimation(.spring()) { showSavedToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        withAnimation(.easeOut) { showSavedToast = false }
                    }
                }) {
                    Text("Save Profile")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                // BMI section (shown after Save is tapped successfully)
                if let bmi = calculatedBMI {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Body Mass Index (BMI)")
                            .font(.headline)

                        HStack {
                            Text(String(format: "%.1f", bmi))
                                .font(.title2.bold())

                            Spacer()
                        }
                        Text("This is an approximate BMI value based on your saved height and weight. It’s just a screening number and not a diagnosis.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        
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

                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }

            Spacer(minLength: 80)

            // Add logo at the bottom
            Image("PaywallIcon")
                .resizable()
                .frame(width: 60, height: 60)
                .opacity(0.7)
                .padding(.horizontal)
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .onTapGesture { focusedField = nil }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
                    .font(.headline)
            }

            if showSettingsButton {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(destination: SettingsView()) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
        }
        .overlay(alignment: .top) {
            if showSavedToast {
                SavedToastView(text: "Profile saved")
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear(perform: loadExistingProfile)
    }

    // MARK: - Loading & Saving

    private func loadExistingProfile() {
        let profile = dataManager.userProfile
        if let age = profile.age { ageText = String(age) }
        if let gender = profile.gender { selectedGender = gender }
        if let h = profile.height { heightText = String(format: "%.0f", h) }
        if let w = profile.weight { weightText = String(format: "%.1f", w) }
        if let level = profile.exerciseLevel { selectedExerciseLevel = level }

        // Optionally, pre-calc BMI on load
        if let h = profile.height, let w = profile.weight, h > 0 {
            let heightInMeters = h / 100.0
            calculatedBMI = w / (heightInMeters * heightInMeters)
        }
    }

    private func saveProfile() {
        var profile = dataManager.userProfile

        profile.age = Int(ageText)
        profile.gender = selectedGender

        let heightValue = Double(heightText.replacingOccurrences(of: ",", with: ".")) ?? 0
        let weightValue = Double(weightText.replacingOccurrences(of: ",", with: ".")) ?? 0

        profile.height = heightValue
        profile.weight = weightValue
        profile.exerciseLevel = selectedExerciseLevel

        // BMI calculation
        if heightValue > 0 && weightValue > 0 {
            let heightInMeters = heightValue / 100.0
            let bmi = weightValue / (heightInMeters * heightInMeters)
            calculatedBMI = bmi
        } else {
            calculatedBMI = nil
        }

        dataManager.updateUserProfile(profile)
    }
}

private struct SavedToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .shadow(radius: 6)
    }
}

#Preview {
    NavigationStack { AccountView() }
}
