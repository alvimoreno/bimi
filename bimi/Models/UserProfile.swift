import Foundation

struct UserProfile: Codable {
    var age: Int?
    var gender: Gender?
    var height: Double? // in cm
    var weight: Double? // in kg
    var exerciseLevel: ExerciseLevel?
    var isLoggedIn: Bool = false
    var isPregnant: Bool?
    var isLactating: Bool?
    
    var isProfileComplete: Bool {
        return age != nil && gender != nil && height != nil && weight != nil && exerciseLevel != nil
    }
}

enum Gender: String, CaseIterable, Codable {
    case male = "Male"
    case female = "Female"
    case other = "Other"
}

enum ExerciseLevel: String, CaseIterable, Codable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"
    
    var description: String {
        switch self {
        case .low: return "Sedentary lifestyle"
        case .medium: return "Moderate activity"
        case .high: return "Very active"
        }
    }
}

// UserProfile.swift
enum DTTimeFrame: String, CaseIterable, Codable {
    case daily = "Daily"
    case weekly = "Weekly"
    case monthly = "Monthly"
    case yearly = "Yearly"
}
