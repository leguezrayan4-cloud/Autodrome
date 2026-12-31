import SwiftUI

/// Atelier mécanique et réglages de conduite d'AUTODROME.
///
/// Toutes les améliorations actives calculent en direct les vrais paramètres
/// physiques transmis à `SCNPhysicsVehicle` via `ComputedVehiclePhysics`.
struct WorkshopView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared

    let initialInstanceID: UUID?

    @State private var selectedInstanceID: UUID?
    @State private var feedbackMessage: String?

    init(initialInstanceID: UUID? = nil) {
        self.initialInstanceID = initialInstanceID
    }

    private var activeRecord: OwnedVehicleRecord? {
        if let id = selectedInstanceID, let match = gameState.ownedVehicle(instanceID: id) {
            return match
        }
        return gameState.ownedVehicles.first
    }

    private var activeSpec: VehicleSpec? {
        activeRecord.flatMap { VehicleCatalog.spec(for: $0.vehicleSpecID) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.045, green: 0.048, blue: 0.06).ignoresSafeArea()

                if let record = activeRecord, let spec = activeSpec {
                    let computed = ComputedVehiclePhysics.compute(
                        base: spec.basePhysics,
                        loadout: record.upgrades,
                        tuning: record.tuning
                    )
                    ScrollView {
                        VStack(spacing: 16) {
                            vehiclePicker
                            physicsSummaryCard(base: spec.basePhysics, current: computed)
                            maintenanceCard(record: record)
                            upgradesSection(record: record)
                            tuningSection(record: record)
                        }
                        .padding(18)
                    }
                } else {
                    Text("Aucun véhicule disponible.")
                        .foregroundColor(.white.opacity(0.6))
                }
            }
            .navigationTitle("Atelier")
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
            .onAppear {
                selectedInstanceID = initialInstanceID ?? gameState.ownedVehicles.first?.instanceID
            }
            .alert("Atelier", isPresented: showFeedback) {
                Button("OK", role: .cancel) { feedbackMessage = nil }
            } message: {
                Text(feedbackMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var vehiclePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(gameState.ownedVehicles) { record in
                    let isSelected = record.instanceID == activeRecord?.instanceID
                    let name = VehicleCatalog.spec(for: record.vehicleSpecID)?.displayName ?? record.vehicleSpecID
                    Button {
                        selectedInstanceID = record.instanceID
                    } label: {
                        Text(name)
                            .font(.caption.weight(.bold))
                            .foregroundColor(isSelected ? .black : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(isSelected ? Color.white : Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func physicsSummaryCard(base: VehicleBasePhysics, current: ComputedVehiclePhysics) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PARAMÈTRES PHYSIQUES ACTIFS")
                .font(.caption2.weight(.heavy))
                .tracking(1.4)
                .foregroundColor(.white.opacity(0.6))

            HStack(spacing: 8) {
                physicsMetric(label: "Masse", base: "\(Int(base.massKg))", now: "\(Int(current.massKg)) kg")
                physicsMetric(label: "Moteur", base: "\(Int(base.baseEngineForce))", now: "\(Int(current.engineForce)) N")
                physicsMetric(label: "Freins", base: "\(Int(base.baseBrakingForce))", now: "\(Int(current.brakingForce)) N")
                physicsMetric(label: "Grip", base: String(format: "%.2f", base.baseFrictionSlip), now: String(format: "%.2f", current.frictionSlip))
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func physicsMetric(label: String, base: String, now: String) -> some View {
        VStack(spacing: 3) {
            Text(now)
                .font(.caption.monospacedDigit().weight(.bold))
                .foregroundColor(.white)
            Text("base \(base)")
                .font(.system(size: 9))
                .foregroundColor(.white.opacity(0.45))
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }

    private func maintenanceCard(record: OwnedVehicleRecord) -> some View {
        let cost = EconomyConfig.maintenanceCost(for: record.condition, baseVehiclePrice: record.purchasePrice)
        return HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("État mécanique moyen : \(Int((record.condition.average * 100).rounded()))%")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Text(cost > 0 ? "Révision complète disponible" : "Véhicule en parfait état")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.65))
            }
            Spacer()
            Button {
                switch gameState.repairVehicle(instanceID: record.instanceID) {
                case .success(let spent):
                    feedbackMessage = spent > 0 ? "Révision effectuée (\(CurrencyFormatter.format(spent)))." : "Aucune réparation nécessaire."
                case .failure(let error):
                    feedbackMessage = error.localizedDescription
                }
            } label: {
                Text(cost > 0 ? CurrencyFormatter.format(cost) : "OK")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(cost > 0 ? Color.green : Color.white.opacity(0.3)))
            }
            .disabled(cost == 0)
        }
        .padding(14)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
    }

    private func upgradesSection(record: OwnedVehicleRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AMÉLIORATIONS MÉCANIQUES")
                .font(.caption2.weight(.heavy))
                .tracking(1.4)
                .foregroundColor(.white.opacity(0.6))

            ForEach(UpgradeCategory.allCases) { category in
                let level = record.upgrades.level(for: category)
                let isMax = level >= UpgradeCategory.maxLevel
                let cost = isMax ? 0 : EconomyConfig.upgradeCost(
                    category: category,
                    targetLevel: level + 1,
                    baseVehiclePrice: record.purchasePrice
                )

                HStack(spacing: 12) {
                    Image(systemName: category.systemImageName)
                        .foregroundColor(.white)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(category.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                            if !category.affectsCurrentPhysics {
                                Text("Structure prête")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                            }
                        }
                        HStack(spacing: 4) {
                            ForEach(0..<UpgradeCategory.maxLevel, id: \.self) { pip in
                                Capsule()
                                    .fill(pip < level ? Color.red : Color.white.opacity(0.16))
                                    .frame(width: 18, height: 4)
                            }
                        }
                    }

                    Spacer()

                    Button {
                        switch gameState.purchaseUpgrade(instanceID: record.instanceID, category: category) {
                        case .success(let newLevel):
                            feedbackMessage = "\(category.displayName) passé au niveau \(newLevel)."
                        case .failure(let error):
                            feedbackMessage = error.localizedDescription
                        }
                    } label: {
                        Text(isMax ? "MAX" : CurrencyFormatter.format(cost))
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundColor(isMax ? .white.opacity(0.5) : .black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(isMax ? Color.white.opacity(0.1) : Color.white))
                    }
                    .disabled(isMax)
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func tuningSection(record: OwnedVehicleRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RÉGLAGES DE CONDUITE")
                .font(.caption2.weight(.heavy))
                .tracking(1.4)
                .foregroundColor(.white.opacity(0.6))

            VStack(spacing: 12) {
                tuningSlider(
                    title: "Rigidité suspensions",
                    value: Binding(
                        get: { record.tuning.suspensionBias },
                        set: { newVal in
                            var t = record.tuning
                            t.suspensionBias = newVal
                            gameState.updateTuning(t, for: record.instanceID)
                        }
                    ),
                    range: -1.0...1.0,
                    label: String(format: "%+.2f", record.tuning.suspensionBias)
                )

                tuningSlider(
                    title: "Ratio de direction",
                    value: Binding(
                        get: { record.tuning.steeringRatio },
                        set: { newVal in
                            var t = record.tuning
                            t.steeringRatio = newVal
                            gameState.updateTuning(t, for: record.instanceID)
                        }
                    ),
                    range: 0.7...1.3,
                    label: String(format: "%.2fx", record.tuning.steeringRatio)
                )

                tuningSlider(
                    title: "Répartition freinage (préparé)",
                    value: Binding(
                        get: { record.tuning.brakeBias },
                        set: { newVal in
                            var t = record.tuning
                            t.brakeBias = newVal
                            gameState.updateTuning(t, for: record.instanceID)
                        }
                    ),
                    range: -1.0...1.0,
                    label: String(format: "%+.2f", record.tuning.brakeBias)
                )
            }
            .padding(14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func tuningSlider(title: String, value: Binding<Double>, range: ClosedRange<Double>, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                Spacer()
                Text(label)
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.white.opacity(0.7))
            }
            Slider(value: value, in: range)
        }
    }

    private var showFeedback: Binding<Bool> {
        Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )
    }
}
