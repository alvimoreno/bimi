import SwiftUI

struct StartupView: View {
    @State private var isAnimating = false
    @State private var showMainApp = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()   // << BLACK BACKGROUND

            VStack(spacing: 30) {
                Image("LoadingLogo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 150, height: 150)
                    .scaleEffect(isAnimating ? 1.2 : 1.0)
                    .animation(
                        Animation.easeInOut(duration: 1.5)
                            .repeatForever(autoreverses: true),
                        value: isAnimating
                    )

                Text("Bimi")
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .opacity(isAnimating ? 1.0 : 0.5)
                    .animation(
                        Animation.easeInOut(duration: 2.0)
                            .repeatForever(autoreverses: true),
                        value: isAnimating
                    )
            }
        }
        .onAppear {
            isAnimating = true
            // Simulate loading time
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation(.easeInOut(duration: 0.5)) {
                    showMainApp = true
                }
            }
        }
        .fullScreenCover(isPresented: $showMainApp) {
            // Main app takes care of paywall display
            MainTabView()
        }
    }
}

#Preview {
    StartupView()
}
