import SwiftUI

/// Orchestrates the full launch sequence: cinematic SceneKit shot,
/// then the AUTODROME logo reveal, then a fade to black, then the
/// completion callback that hands control back to `RootFlowView`.
///
/// Lorsque les ressources externes (`Resources/`) sont volontairement absentes,
/// propose un accès direct au menu principal sans bloquer l'application.
struct LaunchScreenView: View {
    let onFinished: () -> Void

    @State private var showLogo = false
    @State private var logoGlow = false
    @State private var fadeOutEverything = false
    @State private var cinematicError: String?
    @State private var scheduledWorkItems: [DispatchWorkItem] = []

    private let cinematicDuration: Double = 7.5
    private let logoAppearDelay: Double = 6.0
    private let logoHoldDuration: Double = 2.2
    private let fadeOutDuration: Double = 0.8

    var body: some View {
        ZStack {
            CinematicCarSceneView(duration: cinematicDuration) { error in
                cancelScheduledSequence()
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
        .onDisappear(perform: cancelScheduledSequence)
    }

    private func scheduleSequence() {
        cancelScheduledSequence()

        let logoItem = DispatchWorkItem {
            guard cinematicError == nil else { return }
            withAnimation(.easeOut(duration: 0.9)) {
                showLogo = true
            }
            withAnimation(.easeInOut(duration: 1.4).delay(0.3)) {
                logoGlow = true
            }
        }

        let fadeStart = logoAppearDelay + logoHoldDuration
        let fadeItem = DispatchWorkItem {
            guard cinematicError == nil else { return }
            withAnimation(.easeIn(duration: fadeOutDuration)) {
                fadeOutEverything = true
            }
        }

        let finish = fadeStart + fadeOutDuration + 0.1
        let finishItem = DispatchWorkItem {
            if cinematicError == nil {
                onFinished()
            }
        }

        scheduledWorkItems = [logoItem, fadeItem, finishItem]
        DispatchQueue.main.asyncAfter(deadline: .now() + logoAppearDelay, execute: logoItem)
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeStart, execute: fadeItem)
        DispatchQueue.main.asyncAfter(deadline: .now() + finish, execute: finishItem)
    }

    private func cancelScheduledSequence() {
        for item in scheduledWorkItems {
            item.cancel()
        }
        scheduledWorkItems.removeAll()
    }

    private func loadErrorView(_ error: String) -> some View {
        VStack(spacing: 16) {
            Text("AUTODROME")
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .tracking(6)
                .foregroundColor(.white)

            Text("Cinématique indisponible (ressources externes absentes)")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.orange)
                .multilineTextAlignment(.center)

            Text(error)
                .font(.caption)
                .foregroundColor(.white.opacity(0.72))
                .multilineTextAlignment(.center)

            Button {
                cancelScheduledSequence()
                onFinished()
            } label: {
                Text("Entrer dans AUTODROME")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.white))
            }
            .padding(.top, 6)
        }
        .padding(28)
        .background(Color.black.opacity(0.94))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
