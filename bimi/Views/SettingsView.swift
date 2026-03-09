//
//  SettingsView.swift
//  diet-track
//
//  Created by Alvi Moreno on 22/11/2025.
//

import SwiftUI

struct SettingsView: View {
    @AppStorage("savePhotosToRoll") private var savePhotosToRoll: Bool = true
    @AppStorage("notificationsEnabled") private var notificationsEnabled: Bool = true

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {

            // MARK: - Camera Section
            Section("Camera") {
                Toggle("Save photos to Camera Roll", isOn: $savePhotosToRoll)
            }

            // MARK: - Notifications Section (added)
            Section("Notifications") {
                Toggle("Notifications", isOn: $notificationsEnabled)
                    .onChange(of: notificationsEnabled) { enabled in
                        if enabled {
                            NotificationManager.shared.requestAuthorizationIfNeeded { granted in
                                if granted {
                                    NotificationManager.shared.scheduleDailyMealReminders()
                                } else {
                                    // User denied permission → turn toggle back off
                                    notificationsEnabled = false
                                }
                            }
                        } else {
                            NotificationManager.shared.cancelMealReminders()
                        }
                    }
            }

            // MARK: - Legal
            Section("Legal") {
                Link("Privacy Policy",
                     destination: URL(string: "https://alvimoreno.wixsite.com/mysite/privacy-policy")!)
                Link("Terms & Conditions",
                     destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }

            // MARK: - About
            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundColor(.secondary)
                }

                NavigationLink("Sources & References") {
                    SourcesView()
                }

                Link("Help & FAQ",
                     destination: URL(string: "https://alvimoreno.wixsite.com/mysite/help")!)
            }

        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
