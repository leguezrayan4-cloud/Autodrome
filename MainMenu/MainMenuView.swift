import SwiftUI

/// Menu principal immersif d'AUTODROME.
///
/// S'ouvre sur le showroom 3D vivant avec transition mécanique, affichage
/// du solde/niveau joueur et cartes horizontales reliées aux vrais systèmes Phase 2.
struct MainMenuView: View {
    @ObservedObject private var selectionCoordinator = GarageSelectionCoordinator.shared
    @ObservedObject private var gameState = AutodromeGameState.shared
    @StateObject private var thumbnailCache = VehicleThumbnailCache.shared

    @State private var pendingSection: MenuSection?
    @State private var isSettingsPresented = false
    @State private var isDrivingPresented = false
    @State private var isGaragePresented = false
    @State private var isCollectionPresented = false
    @State private var isDealershipPresented = false
    @State private var isCustomizationPresented = false
    @State private var isWorkshopPresented = false
    @State private var isGarageManagerPresented = false
    @State private var loadErrors: [String] = []

    @State private var headerRevealed = false
    @State private var sweepProgress: CGFloat = 0
    @State private var cardsRevealed = false

    private var anyModalOpen: Bool {
        isGaragePresented || isDrivingPresented || isCollectionPresented ||
        isDealershipPresented || isCustomizationPresented || isWorkshopPresented ||
        isGarageManagerPresented || isSettingsPresented
    }

    var body: some View {
        ZStack {
            GarageLobbySceneView(
                parkedVehicles: selectionCoordinator.parkedVehicles,
                selectedVehicleID: selectionCoordinator.selectedVehicleID,
                cameraTarget: selectionCoordinator.activeCameraTarget,
                showroomController: nil,
                allowsOrbitGestures: false,
                idleOrbit: true,
                suspendRendering: anyModalOpen,
                onLoadErrors: { loadErrors = $0 }
            )
            .ignoresSafeArea()

            LinearGradient(
                colors: [
                    Color.black.opacity(0.64),
                    Color.black.opacity(0.20),
                    Color.black.opacity(0.86)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .opacity(headerRevealed ? 1 : 0)
                    .offset(y: headerRevealed ? 0 : -18)

                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, .red.opacity(0.85), .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1.5)
                    .scaleEffect(x: sweepProgress, anchor: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .opacity(headerRevealed ? 0.9 : 0)

                Spacer()

                if let active = selectionCoordinator.selectedVehicleSpec {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(active.category.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(2.2)
                                .foregroundColor(.red.opacity(0.95))
                            if !VehicleResourceAvailability.hasUSZModel(resourceName: active.modelResourceName) {
                                Text("• RESSOURCE 3D ABSENTE")
                                    .font(.system(size: 9, weight: .bold))
                                    .tracking(1.4)
                                    .foregroundColor(.orange)
                            }
                        }
                        Text(active.displayName)
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .opacity(cardsRevealed ? 1 : 0)
                    .offset(y: cardsRevealed ? 0 : 12)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(Array(MenuSection.allCases.enumerated()), id: \.element.id) { index, section in
                            MenuCardView(
                                section: section,
                                thumbnail: thumbnailFor(section: section)
                            ) {
                                handleSelection(section)
                            }
                            .opacity(cardsRevealed ? 1 : 0)
                            .offset(x: cardsRevealed ? 0 : 34)
                            .animation(
                                .spring(response: 0.56, dampingFraction: 0.84)
                                    .delay(Double(min(index, 5)) * 0.05),
                                value: cardsRevealed
                            )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 26)
                }
            }
        }
        .statusBarHidden(true)
        .onAppear {
            selectionCoordinator.parkedVehicles.forEach { parked in
                if let spec = VehicleCatalog.spec(for: parked.vehicleID) {
                    thumbnailCache.loadThumbnailIfNeeded(for: spec)
                }
            }
            ShowroomAudioEngine.shared.playCameraWhoosh()
            ShowroomAudioEngine.shared.startAmbience()
            runMechanicalEntrance()
        }
        .alert(item: $pendingSection) { section in
            Alert(
                title: Text(section.title),
                message: Text("Bientôt disponible — cette section sera développée à une prochaine phase."),
                dismissButton: .default(Text("OK"))
            )
        }
        .fullScreenCover(isPresented: $isSettingsPresented) { GameSettingsView() }
        .fullScreenCover(isPresented: $isDrivingPresented) { DrivingWorldEntryView() }
        .fullScreenCover(isPresented: $isGaragePresented) { GarageLobbyView() }
        .fullScreenCover(isPresented: $isCollectionPresented) { CollectionView() }
        .fullScreenCover(isPresented: $isDealershipPresented) { DealershipView() }
        .fullScreenCover(isPresented: $isCustomizationPresented) { CustomizationView() }
        .fullScreenCover(isPresented: $isWorkshopPresented) { WorkshopView() }
        .fullScreenCover(isPresented: $isGarageManagerPresented) { GarageManagerView() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AUTODROME")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .tracking(5)
                    .foregroundColor(.white)
                    .shadow(color: .red.opacity(0.45), radius: 14)

                Text("NIV. \(gameState.level) • \(gameState.ownedVehicles.count) VÉHICULES • \(gameState.activeGarage?.name.uppercased() ?? "GARAGE")")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.6)
                    .foregroundColor(.white.opacity(0.68))
            }

            Spacer()

            Text(CurrencyFormatter.format(gameState.balance))
                .font(.subheadline.monospacedDigit().weight(.heavy))
                .foregroundColor(.green)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.56), in: Capsule())
                .overlay(Capsule().stroke(Color.green.opacity(0.35), lineWidth: 1))

            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.black.opacity(0.5), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .accessibilityLabel("Paramètres")
        }
    }

    private func thumbnailFor(section: MenuSection) -> UIImage? {
        guard section == .garage else {
            return nil
        }
        return thumbnailCache.thumbnails[selectionCoordinator.selectedVehicleID]
    }

    private func handleSelection(_ section: MenuSection) {
        ShowroomAudioEngine.shared.playMechanicalCue()
        switch section {
        case .garage: isGaragePresented = true
        case .collection: isCollectionPresented = true
        case .dealerships: isDealershipPresented = true
        case .customization: isCustomizationPresented = true
        case .upgrades: isWorkshopPresented = true
        case .garages: isGarageManagerPresented = true
        case .openWorld: isDrivingPresented = true
        case .settings: isSettingsPresented = true
        default: pendingSection = section
        }
    }

    private func runMechanicalEntrance() {
        withAnimation(.easeOut(duration: 0.45)) { headerRevealed = true }
        withAnimation(.easeInOut(duration: 0.65).delay(0.12)) { sweepProgress = 1.0 }
        withAnimation(.easeOut(duration: 0.5).delay(0.24)) { cardsRevealed = true }
    }
}
