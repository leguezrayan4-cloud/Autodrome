import SwiftUI

/// One tappable tile in the main menu grid. Visually distinguishes
/// implemented sections from ones that are still placeholders, so the
/// distinction stays honest as more sections come online over time.
struct MenuTile: View {
    let section: MenuSection
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: section.systemImageName)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(.white.opacity(section.isImplemented ? 1 : 0.55))

                Text(section.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white.opacity(section.isImplemented ? 1 : 0.55))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 110)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
