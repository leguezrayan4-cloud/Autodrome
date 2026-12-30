import SwiftUI

/// Orchestrates the full launch sequence: cinematic SceneKit shot,
/// then the AUTODROME logo reveal, then a fade to black, then the
/// completion callback that hands control back to `RootFlowView`.
struct LaunchScreenView: View {
    let onFinished: () -> Void

    @State private var showLogo = false
    @State private var logoGlow = false
    @State private var fadeOutEverything = false
    @State private var cinematicError: String?

    // Tunable timings (seconds). Total runtime ≈ 8.3s, inside the
    // requested 6–10s window.
    private let cinematicDuration: Double = 7.5
    private let logoAppearDelay: Double = 6.0
    private let logoHoldDuration: Double = 2.2
    private let fadeOutDuration: Double = 0.8

    var body: some View {
        ZStack {
            CinematicCarSceneView(duration: cinematicDuration) { error in
                cinematicError = error
            }
                .ignoresSafeArea()

            if showLogo && cinematicError == nil {
                LogoRevealView(glow: logoGlow)
                    .transition(.opacity)
            }

            if cinematicError == nil {
                Color.black
                    .opacity(fadeOutEverything ? 1 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            } else if let cinematicError {
                loadErrorView(cinematicError)
                    .transition(.opacity)
            }
        }
        .onAppear(perform: scheduleSequence)
    }

    private func scheduleSequence() {
        DispatchQueue.main.asyncAfter(deadline: .now() + logoAppearDelay) {
            withAnimation(.easeOut(duration: 0.9)) {
                showLogo = true
            }
            withAnimation(.easeInOut(duration: 1.4).delay(0.3)) {
                logoGlow = true
            }
        }

        let fadeStart = logoAppearDelay + logoHoldDuration
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeStart) {
            guard cinematicError == nil else { return }
            withAnimation(.easeIn(duration: fadeOutDuration)) {
                fadeOutEverything = true
            }
        }

        let finish = fadeStart + fadeOutDuration + 0.1
        DispatchQueue.main.asyncAfter(deadline: .now() + finish) {
            if cinematicError == nil {
                onFinished()
            }
        }
    }

    private func loadErrorView(_ error: String) -> some View {
        VStack(spacing: 12) {
            Text("Impossible de charger la cinématique")
                .font(.headline)
            Text(error)
                .font(.footnote)
                .multilineTextAlignment(.center)
        }
        .foregroundColor(.white)
        .padding(24)
        .background(Color.black.opacity(0.9))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
