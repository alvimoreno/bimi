import SwiftUI

struct PaywallView: View {
    @ObservedObject private var sub = SubscriptionManager.shared

    private var showsFreeTrial: Bool {
        sub.hasIntroFreeTrial && sub.isEligibleForIntroOffer
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    Image("PaywallIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .padding(.top, 24)

                    Text("Get Access to Bimi")
                        .font(.system(size: 28, weight: .bold, design: .rounded))

                    Text("Unlock full AI-powered meal analysis and personalized insights.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    // Value props
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Up to \(SubscriptionInfo.maxDailyUploads) meal analyses per day", systemImage: "checkmark")
                        Label("AI nutrient breakdowns", systemImage: "wand.and.stars")
                        Label("Trends & charts", systemImage: "chart.bar")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.gray.opacity(0.08)))
                    .padding(.horizontal)

                    // Price row (trial-aware)
                    VStack(spacing: 4) {
                        if showsFreeTrial {
                            Text(sub.introOfferHeadline ?? "1-month free trial")
                                .font(.title3).bold()
                            Text("Then \(sub.displayPrice ?? SubscriptionInfo.monthlyPriceFallback) / month. Cancel anytime.")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        } else {
                            Text("\(sub.displayPrice ?? SubscriptionInfo.monthlyPriceFallback) / month")
                                .font(.title3).bold()
                            Text("Cancel anytime")
                                .font(.footnote)
                                .foregroundColor(.secondary)
                        }
                    }

                    // Subscribe
                    Button(action: {
                        sub.purchaseSubscription()
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "crown.fill")
                            Text(showsFreeTrial ? "Start free trial" : "Subscribe")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.horizontal)

                    if showsFreeTrial {
                        Text("Your trial converts to a paid subscription unless canceled at least 24 hours before the trial ends.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    // Restore purchases
                    Button("Restore Purchases") {
                        sub.restorePurchases()
                    }
                    .font(.footnote)
                    .padding(.top, 6)

                    // Legal text
                    Text("""
                    Payment is handled by Apple. Subscription renews automatically unless canceled at least 24 hours before the end of the current period. Manage your subscription in App Store settings.
                    """)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .padding(.bottom, 8)

                    // Legal links
                    VStack(spacing: 4) {
                        Link("Privacy Policy",
                             destination: URL(string: "https://alvimoreno.wixsite.com/mysite/privacy-policy")!)
                        Link("Terms of Use",
                             destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    }
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .padding()
                }
            }
            .navigationTitle("Access")
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled(true)
        .onAppear {
            sub.checkSubscriptionStatus()
        }
    }
}

#Preview {
    PaywallView()
}
