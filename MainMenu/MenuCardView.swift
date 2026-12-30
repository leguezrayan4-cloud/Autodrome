import SwiftUI
import UIKit

/// Grande carte horizontale de navigation pour le menu principal AUTODROME.
///
/// Présente un visuel représentatif (vignette 3D réelle pour le showroom/garage
/// ou composition architecturale pour les autres sections) et un statut honnête.
struct MenuCardView: View {
    let section: MenuSection
    let thumbnail: UIImage?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                cardBackground

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.05),
                        Color.black.opacity(0.55),
                        Color.black.opacity(0.92)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: section.systemImageName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(section.isImplemented ? .white : .white.opacity(0.55))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(section.isImplemented ? 0.14 : 0.06), in: Circle())

                        Spacer()

                        Text(section.isImplemented ? "ACTIF" : "BIENTÔT")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.2)
                            .foregroundColor(section.isImplemented ? Color.black : Color.white.opacity(0.65))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(section.isImplemented ? Color.white : Color.white.opacity(0.14))
                            )
                    }

                    Spacer()

                    Text(section.title)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(section.isImplemented ? 1.0 : 0.65))

                    Text(section.subtitle)
                        .font(.caption)
                        .foregroundColor(.white.opacity(section.isImplemented ? 0.78 : 0.45))
                        .lineLimit(2)
                }
                .padding(16)
            }
            .frame(width: 248, height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        section.isImplemented
                            ? Color.white.opacity(0.28)
                            : Color.white.opacity(0.1),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 8)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cardBackground: some View {
        if let image = thumbnail {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 248, height: 158)
                .clipped()
                .saturation(section.isImplemented ? 1.05 : 0.3)
        } else {
            LinearGradient(
                colors: section.accentGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay(
                Image(systemName: section.systemImageName)
                    .font(.system(size: 84, weight: .thin))
                    .foregroundColor(.white.opacity(0.08))
                    .offset(x: 68, y: -24)
            )
        }
    }
}
