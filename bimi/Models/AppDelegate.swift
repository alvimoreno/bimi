import UIKit
import StoreKit

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        
        // Set notification delegate
        UNUserNotificationCenter.current().delegate = NotificationManager.shared

        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = UIBlurEffect(style: .systemMaterialDark)
        appearance.backgroundColor = UIColor.clear

        UITabBar.appearance().standardAppearance = appearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }

        // Diagnostic fetch
        Task {
            do {
                let all = try await Product.products(for: [SubscriptionInfo.productID])
                print("🧾 products fetched:", all.map { $0.id })
            } catch {
                print("🧾 products fetch error:", error)
            }
        }

        return true
    }
}
