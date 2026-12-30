import SwiftUI

/// Barre horizontale de sélection des voitures intégrée en bas du lobby 3D.
///
/// Chaque case représente une véritable voiture stationnée dans un emplacement
/// du garage et déclenche le déplacement fluide de la caméra 3D vers celle-ci.
struct VehicleSelectionBar: View {
    let parkedVehicles: [GarageParkedVehicle]
    let selectedVehicleID: String
    let onSelect: (String) -> Void

    @StateObject private var thumbnailCache = VehicleThumbnailCache.shared

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(parkedVehicles) { parked in
                        let spec = VehicleCatalog.spec(for: parked.vehicleID)
                        let isSelected = parked.vehicleID == selectedVehicleID
                        Button {
                            onSelect(parked.vehicleID)
                        } label: {
                            VehicleCardView(
                                title: spec?.displayName ?? parked.vehicleID,
                                subtitle: spec?.category ?? parked.slot.displayLabel,
                                thumbnail: thumbnailCache.thumbnails[parked.vehicleID],
                                isSelected: isSelected
                            )
                        }
                        .buttonStyle(.plain)
                        .id(parked.vehicleID)
                        .onAppear {
                            if let spec {
                                thumbnailCache.loadThumbnailIfNeeded(for: spec)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .onChange(of: selectedVehicleID) { newID in
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

private struct VehicleCardView: View {
    let title: String
    let subtitle: String
    let thumbnail: UIImage?
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(white: 0.12)
                        .overlay(
                            Image(systemName: "car.side.fill")
                                .font(.system(size: 26))
                                .foregroundColor(.white.opacity(0.45))
                        )
                }
            }
            .frame(width: 156, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.6))
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(6)
        .frame(width: 168)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(isSelected ? Color.white.opacity(0.14) : Color.black.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(isSelected ? Color.red : Color.white.opacity(0.18), lineWidth: isSelected ? 2 : 1)
        )
    }
}
