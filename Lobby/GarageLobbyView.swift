import SwiftUI

/// Showroom et lobby 3D interactif d'AUTODROME.
///
/// Intègre la sélection horizontale, les angles de caméra d'inspection,
/// les interactions mécaniques réelles, le statut honnête des ressources USDZ
/// et l'accès rapide aux modules Phase 2 (Collection, Concessionnaire,
/// Personnalisation, Atelier, Garages).
struct GarageLobbyView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var selectionCoordinator = GarageSelectionCoordinator.shared
    @ObservedObject private var gameState = AutodromeGameState.shared
    @StateObject private var showroomController = VehicleShowroomController()

    @State private var activeViewpoint: ShowroomViewpoint = .hero
    @State private var showControls = true
    @State private var loadErrors: [String] = []
    @State private var isCollectionPresented = false
    @State private var isDealershipPresented = false
    @State private var isCustomizationPresented = false
    @State private var isWorkshopPresented = false
    @State private var isGarageManagerPresented = false

    private var anyModalPresented: Bool {
        isCollectionPresented || isDealershipPresented || isCustomizationPresented || isWorkshopPresented || isGarageManagerPresented
    }

    var body: some View {
        ZStack {
            GarageLobbySceneView(
                parkedVehicles: selectionCoordinator.parkedVehicles,
                selectedVehicleID: selectionCoordinator.selectedVehicleID,
                cameraTarget: activeCameraTarget,
                showroomController: showroomController,
                allowsOrbitGestures: true,
                idleOrbit: false,
                suspendRendering: anyModalPresented,
                customizationPreview: activeCustomization,
                onLoadErrors: { loadErrors = $0 }
            )
            .ignoresSafeArea()

            VStack(spacing: 10) {
                topBar

                if !loadErrors.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "cube.transparent")
                            .foregroundColor(.orange)
                        Text("Ressources 3D absentes de l'archive légère — showroom actif en mode diagnostic.")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.75), in: Capsule())
                    .overlay(Capsule().stroke(Color.orange.opacity(0.45), lineWidth: 1))
                }

                if let banner = showroomController.statusBanner {
                    Text(banner)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.72), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Spacer()

                if showControls {
                    quickModuleBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))

                    viewpointStrip
                        .transition(.move(edge: .bottom).combined(with: .opacity))

                    interactionBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                VehicleSelectionBar(
                    parkedVehicles: selectionCoordinator.parkedVehicles,
                    selectedVehicleID: selectionCoordinator.selectedVehicleID,
                    onSelect: { vehicleID in
                        activeViewpoint = .hero
                        selectionCoordinator.selectVehicle(id: vehicleID)
                    }
                )
            }
            .animation(.easeInOut(duration: 0.25), value: showControls)
            .animation(.easeInOut(duration: 0.2), value: showroomController.statusBanner)
        }
        .statusBarHidden(true)
        .onAppear {
            ShowroomAudioEngine.shared.startAmbience()
        }
        .onDisappear {
            showroomController.resetAllInteractions(silent: true)
            ShowroomAudioEngine.shared.stopAll()
        }
        .fullScreenCover(isPresented: $isCollectionPresented) {
            CollectionView()
        }
        .fullScreenCover(isPresented: $isDealershipPresented) {
            DealershipView()
        }
        .fullScreenCover(isPresented: $isCustomizationPresented) {
            CustomizationView(initialInstanceID: activeOwnedRecord?.instanceID)
        }
        .fullScreenCover(isPresented: $isWorkshopPresented) {
            WorkshopView(initialInstanceID: activeOwnedRecord?.instanceID)
        }
        .fullScreenCover(isPresented: $isGarageManagerPresented) {
            GarageManagerView()
        }
    }

    private var activeOwnedRecord: OwnedVehicleRecord? {
        gameState.ownedVehicle(forSpecID: selectionCoordinator.selectedVehicleID)
    }

    private var activeCustomization: VehicleCustomizationSnapshot? {
        activeOwnedRecord?.customization
    }

    private var activeCameraTarget: GarageCameraTarget? {
        guard let spec = selectionCoordinator.selectedVehicleSpec,
              let slot = selectionCoordinator.parkedVehicles.first(where: { $0.vehicleID == spec.id })?.slot else {
            return selectionCoordinator.activeCameraTarget
        }
        return activeViewpoint.makeCameraTarget(for: spec, in: slot)
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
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
            .accessibilityLabel("Quitter le showroom")

            Spacer()

            if let spec = selectionCoordinator.selectedVehicleSpec {
                VStack(spacing: 2) {
                    Text(spec.displayName)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                    HStack(spacing: 6) {
                        Text("\(gameState.activeGarage?.name ?? selectionCoordinator.tier.displayName) • \(CurrencyFormatter.format(gameState.balance))")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.72))
                        if showroomController.engineRunning {
                            Text("• \(showroomController.currentRPM) tr/min")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(showroomController.isRevving ? .orange : .green)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.55), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showControls.toggle()
                }
            } label: {
                Image(systemName: showControls ? "eye.slash" : "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.black.opacity(0.58), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }
            .accessibilityLabel(showControls ? "Masquer les contrôles" : "Afficher les contrôles")
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
    }

    private var quickModuleBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                moduleChip(title: "Collection", icon: "square.grid.2x2.fill") { isCollectionPresented = true }
                moduleChip(title: "Concession", icon: "building.2.fill") { isDealershipPresented = true }
                moduleChip(title: "Personnaliser", icon: "paintbrush.fill") { isCustomizationPresented = true }
                moduleChip(title: "Atelier", icon: "wrench.and.screwdriver.fill") { isWorkshopPresented = true }
                moduleChip(title: "Garages", icon: "house.fill") { isGarageManagerPresented = true }
            }
            .padding(.horizontal, 18)
        }
    }

    private func moduleChip(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                Text(title)
                    .font(.caption2.weight(.bold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Color.red.opacity(0.24), in: Capsule())
            .overlay(Capsule().stroke(Color.red.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var viewpointStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ShowroomViewpoint.allCases) { point in
                    let isSelected = activeViewpoint == point
                    Button {
                        ShowroomAudioEngine.shared.playMechanicalCue()
                        activeViewpoint = point
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: point.systemImageName)
                                .font(.caption.weight(.semibold))
                            Text(point.label)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundColor(isSelected ? .black : .white.opacity(0.88))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.white : Color.black.opacity(0.58))
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(isSelected ? 0 : 0.16), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
        }
    }

    private var interactionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                actionButton(
                    title: "Portes",
                    icon: "car.side.arrowtriangle.up",
                    isActive: showroomController.doorsOpen,
                    isAvailable: showroomController.availability.doorsAvailable
                ) {
                    showroomController.toggleDoors()
                }

                actionButton(
                    title: "Coffre",
                    icon: "car.rear",
                    isActive: showroomController.trunkOpen,
                    isAvailable: showroomController.availability.trunkAvailable
                ) {
                    showroomController.toggleTrunk()
                }

                actionButton(
                    title: "Phares",
                    icon: showroomController.headlightsOn ? "headlight.high.beam.fill" : "headlight.low.beam",
                    isActive: showroomController.headlightsOn,
                    isAvailable: showroomController.availability.headlightsAvailable
                ) {
                    showroomController.toggleHeadlights()
                }

                actionButton(
                    title: showroomController.engineRunning ? "Stop" : "Moteur",
                    icon: "power",
                    isActive: showroomController.engineRunning,
                    isAvailable: showroomController.availability.engineAudioAvailable,
                    activeTint: .red
                ) {
                    showroomController.toggleEngine()
                }

                revHoldButton

                actionButton(
                    title: "Roues",
                    icon: "circle.circle",
                    isActive: showroomController.wheelsSpinning,
                    isAvailable: showroomController.availability.wheelsAvailable
                ) {
                    showroomController.toggleWheelSpin()
                }
            }
            .padding(.horizontal, 18)
        }
    }

    private func actionButton(
        title: String,
        icon: String,
        isActive: Bool,
        isAvailable: Bool,
        activeTint: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isAvailable ? icon : "lock.fill")
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.bold))
            }
            .foregroundColor(
                !isAvailable
                    ? .white.opacity(0.42)
                    : (isActive ? (activeTint == .white ? .black : .white) : .white)
            )
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(isActive ? activeTint : Color.black.opacity(0.62))
            )
            .overlay(
                Capsule()
                    .stroke(
                        isAvailable ? Color.white.opacity(isActive ? 0 : 0.2) : Color.white.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var revHoldButton: some View {
        let enabled = showroomController.engineRunning
        return HStack(spacing: 6) {
            Image(systemName: "speedometer")
                .font(.caption.weight(.semibold))
            Text("Régime")
                .font(.caption.weight(.bold))
        }
        .foregroundColor(enabled ? (showroomController.isRevving ? .black : .white) : .white.opacity(0.42))
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(
            Capsule()
                .fill(showroomController.isRevving ? Color.orange : Color.black.opacity(0.62))
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(enabled ? 0.24 : 0.08), lineWidth: 1)
        )
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !showroomController.isRevving {
                        showroomController.setRevving(true)
                    }
                }
                .onEnded { _ in
                    showroomController.setRevving(false)
                }
        )
    }
}
