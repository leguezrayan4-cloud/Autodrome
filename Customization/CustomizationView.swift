import SwiftUI

/// Atelier de personnalisation visuelle relié en direct à `VehicleCustomizationApplier`.
///
/// Applique les changements sur des clones de matériaux SceneKit pour ne jamais
/// altérer `VehicleModelCache.shared` ni les autres exemplaires du même modèle.
struct CustomizationView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var gameState = AutodromeGameState.shared

    let initialInstanceID: UUID?

    @State private var selectedInstanceID: UUID?
    @State private var draft = VehicleCustomizationSnapshot()
    @State private var loadErrors: [String] = []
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

    private var estimatedCost: Int {
        guard let original = activeRecord?.customization else { return 0 }
        var total = 0
        if draft.paintHex != original.paintHex,
           let swatch = PaintSwatch.presets.first(where: { $0.hex == draft.paintHex }) {
            total += swatch.price
        }
        if draft.paintFinish != original.paintFinish, draft.paintFinish != nil {
            total += 850
        }
        if draft.wheelFinishHex != original.wheelFinishHex,
           let wheel = WheelFinishPreset.presets.first(where: { $0.hex == draft.wheelFinishHex }) {
            total += wheel.price
        }
        if draft.caliperColorHex != original.caliperColorHex,
           let caliper = CaliperSwatch.presets.first(where: { $0.hex == draft.caliperColorHex }) {
            total += caliper.price
        }
        if draft.glassTintOpacity != original.glassTintOpacity {
            total += 450
        }
        if draft.rideHeightOffset != original.rideHeightOffset {
            total += 1_200
        }
        if draft.underglowEnabled != original.underglowEnabled && draft.underglowEnabled == true {
            total += 1_600
        }
        return total
    }

    var body: some View {
        ZStack {
            if let spec = activeSpec, let slot = GarageSlot.starterSlots.first {
                GarageLobbySceneView(
                    parkedVehicles: [GarageParkedVehicle(vehicleID: spec.id, slot: slot)],
                    selectedVehicleID: spec.id,
                    cameraTarget: GarageCameraTarget.build(for: spec, in: slot),
                    showroomController: nil,
                    allowsOrbitGestures: true,
                    idleOrbit: false,
                    customizationPreview: draft,
                    onLoadErrors: { loadErrors = $0 }
                )
                .id(activeRecord?.instanceID)
                .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }

            VStack(spacing: 10) {
                topBar

                if let spec = activeSpec, !VehicleResourceAvailability.hasUSZModel(resourceName: spec.modelResourceName) {
                    Text("Aperçu 3D indisponible : modèle USDZ absent de l'archive. Les réglages seront sauvegardés.")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.76), in: Capsule())
                }

                Spacer()

                controlsPanel
            }
        }
        .statusBarHidden(true)
        .onAppear {
            let target = initialInstanceID ?? gameState.ownedVehicles.first?.instanceID
            selectedInstanceID = target
            if let record = target.flatMap({ gameState.ownedVehicle(instanceID: $0) }) {
                draft = record.customization
            }
        }
        .alert("Personnalisation", isPresented: showFeedback) {
            Button("OK", role: .cancel) { feedbackMessage = nil }
        } message: {
            Text(feedbackMessage ?? "")
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.black.opacity(0.58), in: Circle())
            }
            Spacer()
            Text("PERSONNALISATION")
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

    private var controlsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Peinture carrosserie
            Text("Peinture carrosserie")
                .font(.caption.weight(.bold))
                .foregroundColor(.white.opacity(0.85))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(PaintSwatch.presets) { swatch in
                        let isSelected = draft.paintHex == swatch.hex
                        Button {
                            draft.paintHex = swatch.hex
                        } label: {
                            Circle()
                                .fill(Color(uiColor: UIColor(hexString: swatch.hex) ?? .gray))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(isSelected ? Color.white : Color.white.opacity(0.25), lineWidth: isSelected ? 3 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Finition
            HStack(spacing: 8) {
                ForEach(PaintFinish.allCases) { finish in
                    let isSelected = (draft.paintFinish ?? PaintFinish.gloss.rawValue) == finish.rawValue
                    Button {
                        draft.paintFinish = finish.rawValue
                    } label: {
                        Text(finish.displayName)
                            .font(.caption2.weight(.bold))
                            .foregroundColor(isSelected ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(isSelected ? Color.white : Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Jantes & Étriers
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Jantes")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.white.opacity(0.75))
                    HStack(spacing: 6) {
                        ForEach(WheelFinishPreset.presets) { wheel in
                            Button {
                                draft.wheelFinishHex = wheel.hex
                            } label: {
                                Circle()
                                    .fill(Color(uiColor: UIColor(hexString: wheel.hex) ?? .gray))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(draft.wheelFinishHex == wheel.hex ? Color.white : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Étriers")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.white.opacity(0.75))
                    HStack(spacing: 6) {
                        ForEach(CaliperSwatch.presets) { caliper in
                            Button {
                                draft.caliperColorHex = caliper.hex
                            } label: {
                                Circle()
                                    .fill(Color(uiColor: UIColor(hexString: caliper.hex) ?? .red))
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(draft.caliperColorHex == caliper.hex ? Color.white : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Vitres & Hauteur & Néon
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Teinte vitres")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.7))
                    Slider(
                        value: Binding(
                            get: { draft.glassTintOpacity ?? 0.35 },
                            set: { draft.glassTintOpacity = $0 }
                        ),
                        in: 0.15...0.95
                    )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Hauteur caisse")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.7))
                    Slider(
                        value: Binding(
                            get: { draft.rideHeightOffset ?? 0.0 },
                            set: { draft.rideHeightOffset = $0 }
                        ),
                        in: -0.05...0.04
                    )
                }

                Toggle("Éclairage sol", isOn: Binding(
                    get: { draft.underglowEnabled ?? false },
                    set: { draft.underglowEnabled = $0 }
                ))
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: .red))
            }

            HStack {
                Text("Coût estimé : \(CurrencyFormatter.format(estimatedCost))")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundColor(gameState.canAfford(estimatedCost) ? .white : .red)
                Spacer()
                Button {
                    guard let record = activeRecord else { return }
                    switch gameState.applyCustomization(draft, cost: estimatedCost, for: record.instanceID) {
                    case .success:
                        feedbackMessage = "Personnalisation appliquée et sauvegardée."
                    case .failure(let error):
                        feedbackMessage = error.localizedDescription
                    }
                } label: {
                    Text("Appliquer & Sauvegarder")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.white))
                }
            }
        }
        .padding(16)
        .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private var showFeedback: Binding<Bool> {
        Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )
    }
}
