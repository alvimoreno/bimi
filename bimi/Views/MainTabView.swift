import SwiftUI

struct MainTabView: View {
    @ObservedObject private var sub = SubscriptionManager.shared
    @State private var showPaywall: Bool = false

    var body: some View {
        TabView {
            Group {
                if sub.isSubscribed {
                    NavigationStack { MainCameraView() }
                } else {
                    Color.clear
                }
            }
            .tabItem { Label("Camera", systemImage: "camera") }

            NavigationStack { HistoryView() }
                .tabItem { Label("History", systemImage: "clock") }

            NavigationStack { InsightsView() }
                .tabItem { Label("Insights", systemImage: "chart.bar") }

            NavigationStack { AccountView() }
                .tabItem { Label("Account", systemImage: "person.circle") }
        }
        .accentColor(.brown)
        .onAppear {
            sub.checkSubscriptionStatus()
            showPaywall = !sub.isSubscribed
        }
        .onChange(of: sub.isSubscribed) { isSub in
            showPaywall = !isSub
        }
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView()
        }
    }
}
