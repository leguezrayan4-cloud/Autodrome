import SwiftUI

/// Gestion des garages multiples (emplacements, capacité, achat, extension).
///
/// Distingue honnêtement le garage disposant déjà d'un environnement 3D complet
/// (`Showroom Privé`) des propriétés extensibles en attente de leur décor 3D dédié.
struct GarageManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.045, green: 0.048, blue: 0.06).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(gameState.garages) { garage in
                            garageCard(garage)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Garages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Text(CurrencyFormatter.format(gameState.balance))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundColor(.green)
                }
            }
            .alert("Information", isPresented: showFeedback) {
                Button("OK", role: .cancel) { feedbackMessage = nil }
            } message: {
                Text(feedbackMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func garageCard(_ garage: GarageProperty) -> some View {
        let parkedCount = gameState.vehicles(in: garage.id).count
        let isActive = gameState.activeGarageID == garage.id

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(garage.name)
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                    Text("\(garage.districtName) • Niveau \(garage.upgradeLevel)")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.68))
                }
                Spacer()
                Text(garage.isUnlocked ? (isActive ? "ACTIF" : "POSSÉDÉ") : CurrencyFormatter.format(garage.purchasePrice))
                    .font(.caption2.weight(.bold))
                    .foregroundColor(garage.isUnlocked ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(garage.isUnlocked ? (isActive ? Color.green : Color.white) : Color.red.opacity(0.85)))
            }

            HStack(spacing: 12) {
                Label("\(parkedCount)/\(garage.capacity) places", systemImage: "car.2.fill")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.8))

                Spacer()

                Label(
                    garage.is3DEnvironmentBuilt ? "Scène 3D active" : "Décor 3D prévu",
                    systemImage: garage.is3DEnvironmentBuilt ? "cube.fill" : "cube.transparent"
                )
                .font(.caption2)
                .foregroundColor(garage.is3DEnvironmentBuilt ? .green : .orange)
            }

            HStack(spacing: 10) {
                if garage.isUnlocked {
                    Button {
                        gameState.selectGarage(id: garage.id)
                        feedbackMessage = "\(garage.name) défini comme garage actif."
                    } label: {
                        Text(isActive ? "Garage actif" : "Sélectionner")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(isActive ? 0.1 : 0.92), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundColor(isActive ? .white.opacity(0.6) : .black)
                    }
                    .disabled(isActive)

                    if garage.capacity < GarageSlot.maxSupportedCapacity {
                        Button {
                            switch gameState.upgradeGarage(id: garage.id) {
                            case .success:
                                feedbackMessage = "Capacité augmentée à \(garage.capacity + 1) places."
                            case .failure(let error):
                                feedbackMessage = error.localizedDescription
                            }
                        } label: {
                            Text("+1 place (\(CurrencyFormatter.format(garage.upgradeCost)))")
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.blue.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                                .foregroundColor(.white)
                        }
                    }
                } else {
                    Button {
                        switch gameState.purchaseGarage(id: garage.id) {
                        case .success:
                            feedbackMessage = "\(garage.name) acheté avec succès."
                        case .failure(let error):
                            feedbackMessage = error.localizedDescription
                        }
                    } label: {
                        Text("Acheter (\(CurrencyFormatter.format(garage.purchasePrice)))")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.red.opacity(0.9), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.11), lineWidth: 1))
    }

    private var showFeedback: Binding<Bool> {
        Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )
    }
}
