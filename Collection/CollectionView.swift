import SwiftUI

/// Collection complète des véhicules possédés par le joueur.
///
/// Affiche l'identifiant unique de chaque exemplaire, son garage/emplacement,
/// son état mécanique, ses améliorations, la disponibilité réelle du modèle 3D
/// et permet l'entretien, le transfert, l'accès atelier/personnalisation ou la vente.
struct CollectionView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared
    @ObservedObject private var selectionCoordinator = GarageSelectionCoordinator.shared

    @State private var selectedForTransfer: OwnedVehicleRecord?
    @State private var selectedForCustomization: OwnedVehicleRecord?
    @State private var selectedForWorkshop: OwnedVehicleRecord?
    @State private var pendingSale: OwnedVehicleRecord?
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.045, green: 0.048, blue: 0.06).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        summaryHeader

                        ForEach(gameState.ownedVehicles) { record in
                            vehicleCard(for: record)
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Collection (\(gameState.ownedVehicles.count))")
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
            .sheet(item: $selectedForTransfer) { record in
                TransferVehicleSheet(record: record) { message in
                    feedbackMessage = message
                }
            }
            .fullScreenCover(item: $selectedForCustomization) { record in
                CustomizationView(initialInstanceID: record.instanceID)
            }
            .fullScreenCover(item: $selectedForWorkshop) { record in
                WorkshopView(initialInstanceID: record.instanceID)
            }
            .alert(item: $pendingSale) { record in
                let name = VehicleCatalog.spec(for: record.vehicleSpecID)?.displayName ?? "Véhicule"
                let resale = EconomyConfig.resaleValue(
                    for: record.purchasePrice,
                    conditionAverage: record.condition.average
                )
                return Alert(
                    title: Text("Vendre \(name) ?"),
                    message: Text("Vous recevrez \(CurrencyFormatter.format(resale)) selon son état mécanique actuel."),
                    primaryButton: .destructive(Text("Vendre")) {
                        switch gameState.sellVehicle(instanceID: record.instanceID) {
                        case .success(let amount):
                            feedbackMessage = "Véhicule vendu pour \(CurrencyFormatter.format(amount))."
                        case .failure(let error):
                            feedbackMessage = error.localizedDescription
                        }
                    },
                    secondaryButton: .cancel(Text("Annuler"))
                )
            }
            .alert("Information", isPresented: showFeedback) {
                Button("OK", role: .cancel) { feedbackMessage = nil }
            } message: {
                Text(feedbackMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var summaryHeader: some View {
        HStack(spacing: 12) {
            statTile(title: "Véhicules", value: "\(gameState.ownedVehicles.count)")
            statTile(title: "Garages", value: "\(gameState.garages.filter(\.isUnlocked).count)/\(gameState.garages.count)")
            statTile(title: "Niveau", value: "\(gameState.level)")
        }
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.headline.weight(.heavy))
                .foregroundColor(.white)
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.1)
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func vehicleCard(for record: OwnedVehicleRecord) -> some View {
        let spec = VehicleCatalog.spec(for: record.vehicleSpecID)
        let name = spec?.displayName ?? record.vehicleSpecID
        let garageName = gameState.garages.first(where: { $0.id == record.garageID })?.name ?? "Garage"
        let hasModel = spec.map { VehicleResourceAvailability.hasUSZModel(resourceName: $0.modelResourceName) } ?? false
        let repairCost = EconomyConfig.maintenanceCost(for: record.condition, baseVehiclePrice: record.purchasePrice)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(.headline.weight(.bold))
                        .foregroundColor(.white)
                    Text("\(spec?.category ?? "Automobile") • \(garageName) • \(record.slotID)")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.68))
                    Text(String(format: "%.1f km • %d niveaux d'amélioration", record.mileageKm, record.upgrades.totalInstalledLevels))
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.55))
                }

                Spacer()

                Text(hasModel ? "USDZ PRÉSENT" : "USDZ ABSENT")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(hasModel ? .black : .orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(hasModel ? Color.green : Color.orange.opacity(0.18)))
            }

            // État mécanique détaillé
            HStack(spacing: 10) {
                conditionPill(label: "Moteur", value: record.condition.engine)
                conditionPill(label: "Freins", value: record.condition.brakes)
                conditionPill(label: "Pneus", value: record.condition.tires)
                conditionPill(label: "Caisse", value: record.condition.body)
            }

            // Actions reliées aux vrais systèmes
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    actionChip(title: "Showroom", icon: "eye.fill") {
                        selectionCoordinator.selectVehicle(id: record.vehicleSpecID)
                        dismiss()
                    }
                    actionChip(title: "Personnaliser", icon: "paintbrush.fill") {
                        selectedForCustomization = record
                    }
                    actionChip(title: "Atelier", icon: "wrench.and.screwdriver.fill") {
                        selectedForWorkshop = record
                    }
                    actionChip(title: "Transférer", icon: "arrow.left.arrow.right") {
                        selectedForTransfer = record
                    }
                    if repairCost > 0 {
                        actionChip(title: "Réparer (\(CurrencyFormatter.format(repairCost)))", icon: "heart.text.square") {
                            switch gameState.repairVehicle(instanceID: record.instanceID) {
                            case .success(let cost):
                                feedbackMessage = "Entretien terminé (\(CurrencyFormatter.format(cost)))."
                            case .failure(let error):
                                feedbackMessage = error.localizedDescription
                            }
                        }
                    }
                    actionChip(title: "Vendre", icon: "banknote", tint: .red.opacity(0.85)) {
                        pendingSale = record
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.11), lineWidth: 1))
    }

    private func conditionPill(label: String, value: Double) -> some View {
        let pct = Int((min(max(value, 0), 1) * 100).rounded())
        let color: Color = pct >= 75 ? .green : (pct >= 45 ? .orange : .red)
        return VStack(spacing: 3) {
            Text("\(pct)%")
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 8))
    }

    private func actionChip(title: String, icon: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2)
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundColor(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.09), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var showFeedback: Binding<Bool> {
        Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )
    }
}

private struct TransferVehicleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared
    let record: OwnedVehicleRecord
    let onResult: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(gameState.garages.filter(\.isUnlocked)) { garage in
                    let isCurrent = garage.id == record.garageID
                    let freeSlot = gameState.freeSlotID(in: garage.id)
                    Button {
                        switch gameState.transferVehicle(instanceID: record.instanceID, toGarageID: garage.id) {
                        case .success:
                            onResult("Véhicule transféré vers \(garage.name).")
                            dismiss()
                        case .failure(let error):
                            onResult(error.localizedDescription)
                            dismiss()
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(garage.name)
                                    .font(.subheadline.weight(.bold))
                                Text("\(garage.districtName) • \(gameState.vehicles(in: garage.id).count)/\(garage.capacity) places")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if isCurrent {
                                Text("Actuel")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(.green)
                            } else if freeSlot == nil {
                                Text("Plein")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(.red)
                            } else {
                                Image(systemName: "arrow.right.circle.fill")
                                    .foregroundColor(.white)
                            }
                        }
                    }
                    .disabled(isCurrent || freeSlot == nil)
                }
            }
            .navigationTitle("Transférer le véhicule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
