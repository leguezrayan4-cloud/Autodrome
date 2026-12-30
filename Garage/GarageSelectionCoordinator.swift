import Combine
import Foundation

/// Coordinateur de sélection des voitures réellement stationnées dans le garage 3D.
///
/// Prêt pour la barre horizontale du lobby (Étape 4) :
/// - Chaque case correspond à un `GarageParkedVehicle` ayant son emplacement fixe.
/// - Toucher une case émet une `GarageCameraTarget` pour déplacer physiquement
///   et progressivement la caméra vers la voiture sélectionnée.
/// - Les autres voitures restent stationnées à leurs emplacements respectifs.
final class GarageSelectionCoordinator: ObservableObject {
    /// Source de vérité unique partagée par toutes les sections qui
    /// affichent ou modifient la sélection de véhicule (menu principal,
    /// Garage/Lobby, et toute section future qui en aurait besoin).
    ///
    /// Avant l'Étape 3, `GarageLobbyView` recréait sa propre instance de ce
    /// coordinateur à chaque ouverture du Garage, indépendante de celle du
    /// menu principal : la voiture sélectionnée, les emplacements et la
    /// cible de caméra pouvaient donc diverger entre les deux sections, ou
    /// revenir à un état obsolète en quittant le Garage. `shared` élimine
    /// ce risque en garantissant une seule instance vivante pour toute la
    /// session de l'application.
    static let shared = GarageSelectionCoordinator()

    @Published private(set) var tier: GarageTier
    @Published private(set) var parkedVehicles: [GarageParkedVehicle]
    @Published private(set) var selectedVehicleID: String
    @Published private(set) var activeCameraTarget: GarageCameraTarget?

    /// Callback optionnel pour relier directement le futur contrôleur de caméra 3D.
    var onCameraTargetChanged: ((GarageCameraTarget) -> Void)?

    private let saveStore: AutodromeSaveStore

    init(saveStore: AutodromeSaveStore = AutodromeSaveStore()) {
        self.saveStore = saveStore
        let profile = saveStore.loadProfile()
        self.tier = profile.garageTier

        let slots = GarageSlot.starterSlots
        var parked: [GarageParkedVehicle] = []
        for (index, vehicle) in VehicleCatalog.activeVehicles.enumerated() {
            let assignedSlotID = profile.garageSlotAssignments[vehicle.id]
            let slot = slots.first(where: { $0.id == assignedSlotID })
                ?? slots[index % slots.count]
            parked.append(GarageParkedVehicle(vehicleID: vehicle.id, slot: slot))
        }
        self.parkedVehicles = parked

        let fallbackID = parked.first?.vehicleID ?? VehicleCatalog.activeVehicles[0].id
        if parked.contains(where: { $0.vehicleID == profile.activeVehicleID }) {
            self.selectedVehicleID = profile.activeVehicleID
        } else {
            self.selectedVehicleID = fallbackID
        }
        self.activeCameraTarget = computeCameraTarget(for: self.selectedVehicleID)
    }

    var selectedVehicleSpec: VehicleSpec? {
        VehicleCatalog.spec(for: selectedVehicleID)
    }

    /// Sélectionne une voiture présente dans le garage et met à jour la cible caméra.
    func selectVehicle(id vehicleID: String, persist: Bool = true) {
        guard parkedVehicles.contains(where: { $0.vehicleID == vehicleID }) else {
            return
        }
        selectedVehicleID = vehicleID
        if let target = computeCameraTarget(for: vehicleID) {
            activeCameraTarget = target
            onCameraTargetChanged?(target)
        }
        if persist {
            var profile = saveStore.loadProfile()
            profile.activeVehicleID = vehicleID
            saveStore.saveProfile(profile)
        }
    }

    /// Assigne explicitement un emplacement sauvegardé à une voiture.
    func assignSlot(vehicleID: String, slotID: String) {
        guard let slot = GarageSlot.starterSlots.first(where: { $0.id == slotID }),
              let index = parkedVehicles.firstIndex(where: { $0.vehicleID == vehicleID }) else {
            return
        }
        parkedVehicles[index] = GarageParkedVehicle(vehicleID: vehicleID, slot: slot)
        var profile = saveStore.loadProfile()
        profile.garageSlotAssignments[vehicleID] = slotID
        saveStore.saveProfile(profile)

        if selectedVehicleID == vehicleID, let target = computeCameraTarget(for: vehicleID) {
            activeCameraTarget = target
            onCameraTargetChanged?(target)
        }
    }

    func computeCameraTarget(for vehicleID: String) -> GarageCameraTarget? {
        guard let parked = parkedVehicles.first(where: { $0.vehicleID == vehicleID }),
              let spec = VehicleCatalog.spec(for: vehicleID) else {
            return nil
        }
        return GarageCameraTarget.build(for: spec, in: parked.slot)
    }
}
