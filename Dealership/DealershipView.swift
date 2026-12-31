import SwiftUI

/// Concessionnaire 3D interactif d'AUTODROME.
///
/// Réutilise `GarageLobbySceneView` et `VehicleModelCache.shared` pour éviter
/// toute duplication mémoire, et affiche clairement si la ressource USDZ d'un
/// modèle est absente de l'archive légère actuelle.
struct DealershipView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared

    private let listings = DealershipCatalog.listings
    @State private var selectedIndex = 0
    @State private var loadErrors: [String] = []
    @State private var feedbackMessage: String?

    private var currentListing: DealershipListing {
        listings[min(max(selectedIndex, 0), listings.count - 1)]
    }

    private var showcaseParked: [GarageParkedVehicle] {
        guard let slot = GarageSlot.starterSlots.first else { return [] }
        return [GarageParkedVehicle(vehicleID: currentListing.spec.id, slot: slot)]
    }

    private var showcaseTarget: GarageCameraTarget? {
        guard let slot = GarageSlot.starterSlots.first else { return nil }
        return GarageCameraTarget.build(for: currentListing.spec, in: slot)
    }

    var body: some View {
        ZStack {
            GarageLobbySceneView(
                parkedVehicles: showcaseParked,
                selectedVehicleID: currentListing.spec.id,
                cameraTarget: showcaseTarget,
                showroomController: nil,
                allowsOrbitGestures: true,
                idleOrbit: false,
                onLoadErrors: { loadErrors = $0 }
            )
            .id(currentListing.spec.id)
            .ignoresSafeArea()

            VStack(spacing: 12) {
                topBar

                if !currentListing.is3DModelAvailable {
                    HStack(spacing: 8) {
                        Image(systemName: "cube.transparent")
                            .foregroundColor(.orange)
                        Text("Modèle USDZ absent de cette archive légère (\(currentListing.spec.modelResourceName).usdz)")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.75), in: Capsule())
                    .overlay(Capsule().stroke(Color.orange.opacity(0.5), lineWidth: 1))
                }

                Spacer()

                listingCard
            }
        }
        .statusBarHidden(true)
        .alert("Concessionnaire", isPresented: showFeedback) {
            Button("OK", role: .cancel) { feedbackMessage = nil }
        } message: {
            Text(feedbackMessage ?? "")
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.black.opacity(0.58), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }

            Spacer()

            Text("CONCESSIONNAIRE")
                .font(.caption.weight(.heavy))
                .tracking(2)
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.58), in: Capsule())

            Spacer()

            Text(CurrencyFormatter.format(gameState.balance))
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundColor(.green)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.62), in: Capsule())
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
    }

    private var listingCard: some View {
        let listing = currentListing
        let unlocked = gameState.level >= listing.requiredLevel
        let canAfford = gameState.canAfford(listing.price)

        return VStack(spacing: 12) {
            // Sélecteur horizontal des véhicules du catalogue
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(listings.enumerated()), id: \.element.id) { index, item in
                        Button {
                            selectedIndex = index
                        } label: {
                            Text(item.spec.displayName)
                                .font(.caption.weight(.bold))
                                .foregroundColor(index == selectedIndex ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(index == selectedIndex ? Color.white : Color.white.opacity(0.12))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(listing.spec.manufacturer) • \(listing.spec.year)")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.65))
                    Text(listing.spec.displayName)
                        .font(.title3.weight(.heavy))
                        .foregroundColor(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(CurrencyFormatter.format(listing.price))
                        .font(.headline.monospacedDigit().weight(.heavy))
                        .foregroundColor(canAfford ? .green : .red)
                    Text(unlocked ? "Disponible" : "Niveau \(listing.requiredLevel) requis")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(unlocked ? .white.opacity(0.7) : .orange)
                }
            }

            HStack(spacing: 10) {
                specBadge(label: "Puissance", value: "\(listing.horsepower) ch")
                specBadge(label: "Couple", value: "\(listing.torqueNm) Nm")
                specBadge(label: "Poids", value: "\(Int(listing.spec.basePhysics.massKg)) kg")
                specBadge(label: "0-100", value: String(format: "%.1f s", listing.zeroToHundredSec))
            }

            HStack {
                Text("\(listing.engineLayout) • \(listing.drivetrain)")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.7))
                Spacer()
                Button {
                    switch gameState.purchaseVehicle(spec: listing.spec, targetGarageID: gameState.activeGarageID) {
                    case .success:
                        feedbackMessage = "\(listing.spec.displayName) achetée et ajoutée à votre garage !"
                    case .failure(let error):
                        feedbackMessage = error.localizedDescription
                    }
                } label: {
                    Text(unlocked ? "Acheter" : "Verrouillé (niv. \(listing.requiredLevel))")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(unlocked && canAfford ? .black : .white.opacity(0.55))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(unlocked && canAfford ? Color.white : Color.white.opacity(0.14))
                        )
                }
                .disabled(!unlocked)
            }
        }
        .padding(16)
        .background(Color.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func specBadge(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    private var showFeedback: Binding<Bool> {
        Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )
    }
}
