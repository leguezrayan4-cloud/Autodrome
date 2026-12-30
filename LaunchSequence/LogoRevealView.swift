import SwiftUI

/// The AUTODROME wordmark reveal: scales in, then glows, with a thin
/// light bar sweeping in underneath it.
struct LogoRevealView: View {
    let glow: Bool

    var body: some View {
        ZStack {
            Text("AUTODROME")
                .font(.system(size: 54, weight: .heavy, design: .rounded))
                .tracking(6)
                .foregroundColor(.white)
                .shadow(color: .red.opacity(glow ? 0.9 : 0.0), radius: glow ? 28 : 0)
                .shadow(color: .orange.opacity(glow ? 0.5 : 0.0), radius: glow ? 50 : 0)
                .scaleEffect(glow ? 1.0 : 0.92)

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.5), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 220, height: 4)
                .offset(y: 34)
                .opacity(glow ? 1 : 0)
                .scaleEffect(x: glow ? 1 : 0.2, anchor: .center)
        }
    }
}
