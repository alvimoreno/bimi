import SwiftUI

/// Brand loading animation used at launch and as an inline overlay.
/// Pass `showTitle: false` to hide the "Diet-Track" label (for analyze-in-progress).
struct LoadingOverlay: View {
    var showTitle: Bool = true

    @State private var isAnimating = false

    var body: some View {
        ZStack {
            // Dimmed background so it works as an overlay anywhere
            Color.black.opacity(0.35).ignoresSafeArea()

            VStack(spacing: 14) {
                Image("LoadingLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
                    .scaleEffect(isAnimating ? 1.12 : 0.92)
                    .animation(
                        .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                        value: isAnimating
                    )

                if showTitle {
                    Text("Bimi")
                        .font(.title3.weight(.bold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 1)
                }
            }
            .padding(24)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .onAppear { isAnimating = true }
    }
}
