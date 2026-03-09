import Foundation
import StoreKit

@MainActor
class SubscriptionManager: ObservableObject {
    static let shared = SubscriptionManager()

    // MARK: - Published state
    @Published var isSubscribed: Bool = false
    @Published var dailyUploadCount: Int = 0
    @Published var maxDailyUploads: Int = SubscriptionInfo.maxDailyUploads
    @Published var displayPrice: String? = nil   // real price from App Store

    // Intro offer / trial UI (configured in App Store Connect)
    @Published var hasIntroFreeTrial: Bool = false
    @Published var isEligibleForIntroOffer: Bool = false
    @Published var introOfferHeadline: String? = nil // e.g. "7-day free trial"

    // MARK: - Constants
    private let subscriptionProductID = SubscriptionInfo.productID

    // MARK: - Private
    private var product: Product? = nil
    private var updatesTask: Task<Void, Never>? = nil

    // Persisted keys
    private let isSubscribedKey = "isSubscribed"
    private let dailyUploadKey = "dailyUploadCount"
    private let lastUploadDateKey = "lastUploadDate"

    private init() {
        loadLocalState()
        configureStoreKit()
    }

    // MARK: - Public API
    func checkSubscriptionStatus() {
        Task { await refreshEntitlements() }
    }

    func purchaseSubscription() {
        Task {
            do {
                print("🟦 Starting purchase flow...")
                try await ensureProductLoaded()
                guard let product else {
                    print("❌ Product not loaded; cannot purchase.")
                    return
                }

                print("🟦 Purchasing product: \(product.id) ...")
                let result = try await product.purchase()

                switch result {
                case .success(let verification):
                    let transaction = try checkVerified(verification)
                    print("✅ Purchase success. Transaction: \(transaction.id) productID=\(transaction.productID)")

                    // ✅ Immediately unlock UI after a verified purchase (prevents “stuck on paywall”)
                    setSubscribed(true)

                    await transaction.finish()

                    // ✅ Still refresh entitlements to confirm + persist correctly
                    await refreshEntitlements()

                case .userCancelled:
                    print("ℹ️ User cancelled purchase.")
                case .pending:
                    print("ℹ️ Purchase pending (Ask to Buy / SCA).")
                @unknown default:
                    print("⚠️ Unknown purchase result.")
                }
            } catch {
                print("❌ Purchase failed: \(error.localizedDescription)")
            }
        }
    }

    func restorePurchases() {
        Task {
            do {
                print("🟦 Restoring purchases...")
                try await AppStore.sync()
                await refreshEntitlements()
            } catch {
                print("❌ Restore failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Quota helpers
    func canUploadImage() -> Bool {
        isSubscribed || dailyUploadCount < maxDailyUploads
    }

    func incrementUploadCount() {
        dailyUploadCount += 1
        saveUploadCount()
    }

    func resetDailyUploadCount() {
        dailyUploadCount = 0
        saveUploadCount()
    }

    // MARK: - StoreKit wiring
    private func configureStoreKit() {
        // Preload product best-effort
        Task { try? await ensureProductLoaded() }

        // Listen for entitlement updates (renewals, device changes)
        updatesTask?.cancel()
        updatesTask = Task {
            for await update in Transaction.updates {
                do {
                    let transaction = try checkVerified(update)
                    print("🔄 Transaction update: \(transaction.productID)")
                    await transaction.finish()
                    await refreshEntitlements()
                } catch {
                    // ignore unverified
                }
            }
        }

        // Initial entitlement check
        Task { await refreshEntitlements() }
    }

    private func ensureProductLoaded() async throws {
        if product != nil { return }

        let products = try await Product.products(for: [subscriptionProductID])
        guard let first = products.first else {
            throw NSError(
                domain: "StoreKit",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "No products returned for id \(subscriptionProductID). Check App Store Connect + sandbox setup."]
            )
        }

        product = first
        displayPrice = first.displayPrice
        await updateIntroOfferInfo(for: first)
        print("✅ Product loaded: \(first.id) price \(first.displayPrice)")
    }

    private func updateIntroOfferInfo(for product: Product) async {
        // The App Store automatically applies an eligible introductory offer during purchase.
        // We only read offer metadata to drive paywall copy / CTA.
        guard let subInfo = product.subscription else {
            hasIntroFreeTrial = false
            isEligibleForIntroOffer = false
            introOfferHeadline = nil
            return
        }

        if let offer = subInfo.introductoryOffer,
           offer.paymentMode == .freeTrial {
            hasIntroFreeTrial = true
            introOfferHeadline = Self.format(period: offer.period)
        } else {
            hasIntroFreeTrial = false
            introOfferHeadline = nil
        }

        // Eligibility is determined at the subscription-group level.
        do {
            isEligibleForIntroOffer = try await Product.SubscriptionInfo.isEligibleForIntroOffer(for: subInfo.subscriptionGroupID)
        } catch {
            isEligibleForIntroOffer = false
        }
    }

    private static func format(period: Product.SubscriptionPeriod) -> String {
        let value = period.value
        switch period.unit {
        case .day:
            return value == 1 ? "1-day free trial" : "\(value)-day free trial"
        case .week:
            return value == 1 ? "1-week free trial" : "\(value)-week free trial"
        case .month:
            return value == 1 ? "1-month free trial" : "\(value)-month free trial"
        case .year:
            return value == 1 ? "1-year free trial" : "\(value)-year free trial"
        @unknown default:
            return "Free trial"
        }
    }

    private func refreshEntitlements() async {
        var entitled = false

        // 1) Primary: current entitlements
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result else { continue }

            print("🧾 entitlement: \(t.productID) type=\(t.productType) exp=\(String(describing: t.expirationDate)) revoked=\(String(describing: t.revocationDate)) upgraded=\(t.isUpgraded)")

            if t.productID == subscriptionProductID,
               t.revocationDate == nil,
               !t.isUpgraded {
                // If expirationDate is nil (non-expiring) or in the future → entitled
                if let exp = t.expirationDate {
                    entitled = exp > Date()
                } else {
                    entitled = true
                }
                break
            }
        }

        // 2) Fallback: latest(for:) (sandbox sometimes lags currentEntitlements right after purchase)
        if !entitled, let latest = await latestVerifiedTransaction(for: subscriptionProductID) {
            print("🧾 latest(for:): \(latest.productID) exp=\(String(describing: latest.expirationDate)) revoked=\(String(describing: latest.revocationDate)) upgraded=\(latest.isUpgraded)")

            if latest.revocationDate == nil, !latest.isUpgraded {
                if let exp = latest.expirationDate {
                    entitled = exp > Date()
                } else {
                    entitled = true
                }
            }
        }

        setSubscribed(entitled)
    }

    private func latestVerifiedTransaction(for productID: String) async -> Transaction? {
        do {
            if let result = await Transaction.latest(for: productID) {
                switch result {
                case .verified(let t): return t
                case .unverified: return nil
                }
            }
            return nil
        }
    }
    private func setSubscribed(_ newValue: Bool) {
        isSubscribed = newValue
        UserDefaults.standard.set(newValue, forKey: isSubscribedKey)
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw NSError(domain: "StoreKit", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Unverified transaction"])
        case .verified(let safe):
            return safe
        }
    }

    // MARK: - Local persistence
    private func loadLocalState() {
        isSubscribed = UserDefaults.standard.bool(forKey: isSubscribedKey)
        dailyUploadCount = UserDefaults.standard.integer(forKey: dailyUploadKey)

        let lastUploadDate = UserDefaults.standard.object(forKey: lastUploadDateKey) as? Date ?? .distantPast
        if !Calendar.current.isDate(lastUploadDate, inSameDayAs: Date()) {
            resetDailyUploadCount()
        }
    }

    private func saveUploadCount() {
        UserDefaults.standard.set(dailyUploadCount, forKey: dailyUploadKey)
        UserDefaults.standard.set(Date(), forKey: lastUploadDateKey)
    }
}

struct SubscriptionInfo {
    static let monthlyPriceFallback = "€9.99"   // only used until StoreKit price loads
    static let maxDailyUploads = 30
    static let productID = "bimi.access"
}
