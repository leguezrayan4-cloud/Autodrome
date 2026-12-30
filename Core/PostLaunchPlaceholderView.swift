import SwiftUI

/// TEMPORARY DEBUG VIEW — not the lobby.
///
/// Exists only so Step 1 can be verified end to end: does the intro
/// actually hand off control afterwards? Delete this file entirely
/// once the real lobby step is built.
struct PostLaunchPlaceholderView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 12) {
                Text("AUTODROME")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                Text("Lobby — à construire à l'étape suivante")
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.35))
            }
        }
    }
}
