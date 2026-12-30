import SwiftUI

/// Menu principal immersif d'AUTODROME.
///
/// S'ouvre sur le showroom 3D vivant avec une transition mécanique progressive
/// et une navigation par grandes cartes horizontales.
struct MainMenuView: View {
    // Source de vérité unique et partagée pour la sélection des véhicules :
    // le menu principal et le Garage lisent et modifient le même
    // coordinateur, ce qui évite toute désynchronisation (voiture
    // sélectionnée, emplacements, voile caméra) entre les deux sections.
    @ObservedObject private var selectionCoordinator = GarageSelectionCoordinator.shared
    @StateObject private var thumbnailCache = VehicleThumbnailCache.shared

    @State private var pendingSection: MenuSection?
    @State private var isSettingsPresented = false
    @State private var isDrivingPresented = false
    @State private var isGaragePresented = false
    @State private var loadErrors: [String] = []

    @State private var headerRevealed = false
    @State private var sweepProgress: CGFloat = 0
    @State private var cardsRevealed = false

    var body: some View {
        ZStack {
            // Showroom 3D vivant derrière le menu principal
            GarageLobbySceneView(
                parkedVehicles: selectionCoordinator.parkedVehicles,
                selectedVehicleID: selectionCoordinator.selectedVehicleID,
                cameraTarget: selectionCoordinator.activeCameraTarget,
                showroomController: nil,
                allowsOrbitGestures: false,
                idleOrbit: true,
                // Une autre section 3D lourde est ouverte par-dessus le menu
                // (Garage ou Conduite) : son propre rendu continu doit être
                // suspendu pendant ce temps pour ne pas faire tourner deux
                // scènes lourdes en parallèle.
                suspendRendering: isGaragePresented || isDrivingPresented,
                onLoadErrors: { loadErrors = $0 }
            )
            .ignoresSafeArea()

            // Voile cinématique discret pour préserver la lisibilité
            LinearGradient(
                colors: [
                    Color.black.opacity(0.62),
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.84)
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

                // Liseré lumineux de transition mécanique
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
                        Text(active.category.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .tracking(2.2)
                            .foregroundColor(.red.opacity(0.95))
                        Text(active.displayName)
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .opacity(cardsRevealed ? 1 : 0)
                    .offset(y: cardsRevealed ? 0 : 12)
                }

                // Navigation principale par grandes cartes horizontales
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
                                    .delay(Double(min(index, 5)) * 0.055),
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
                message: Text("Bientôt disponible — cette section sera développée à une prochaine étape."),
                dismissButton: .default(Text("OK"))
            )
        }
        .fullScreenCover(isPresented: $isSettingsPresented) {
            GameSettingsView()
        }
        .fullScreenCover(isPresented: $isDrivingPresented) {
            DrivingWorldEntryView()
        }
        .fullScreenCover(isPresented: $isGaragePresented) {
            GarageLobbyView()
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AUTODROME")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .tracking(5)
                    .foregroundColor(.white)
                    .shadow(color: .red.opacity(0.45), radius: 14)

                Text("\(selectionCoordinator.tier.displayName.uppercased()) • \(selectionCoordinator.parkedVehicles.count) VÉHICULES")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.62))
            }

            Spacer()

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
        case .garage:
            isGaragePresented = true
        case .openWorld:
            isDrivingPresented = true
        case .settings:
            isSettingsPresented = true
        default:
            pendingSection = section
        }
    }

    private func runMechanicalEntrance() {
        withAnimation(.easeOut(duration: 0.45)) {
            headerRevealed = true
        }
        withAnimation(.easeInOut(duration: 0.65).delay(0.12)) {
            sweepProgress = 1.0
        }
        withAnimation(.easeOut(duration: 0.5).delay(0.24)) {
            cardsRevealed = true
        }
    }
}
