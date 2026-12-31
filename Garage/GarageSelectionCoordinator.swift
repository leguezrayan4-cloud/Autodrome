import Combine
import Foundation

/// Coordinateur de sélection des voitures réellement stationnées dans le garage 3D.
///
/// Source de vérité unique (`shared`) partagée entre le menu principal, le showroom
/// et la gestion de collection/garages.
final class GarageSelectionCoordinator: ObservableObject {
    static let shared = GarageSelectionCoordinator()

    @Published private(set) var tier: GarageTier
    @Published private(set) var parkedVehicles: [GarageParkedVehicle]
    @Published private(set) var selectedVehicleID: String
    @Published private(set) var activeCameraTarget: GarageCameraTarget?

    var onCameraTargetChanged: ((GarageCameraTarget) -> Void)?

    private let saveStore: AutodromeSaveStore

    init(saveStore: AutodromeSaveStore = AutodromeSaveStore()) {
        self.saveStore = saveStore
        let profile = saveStore.loadProfile()
        self.tier = profile.garageTier

        let slots = GarageSlot.extendedSlots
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

    /// Recharge les emplacements depuis la sauvegarde après un transfert ou un achat.
    func reloadFromStore() {
        let profile = saveStore.loadProfile()
        tier = profile.garageTier
        let slots = GarageSlot.extendedSlots
        var updated: [GarageParkedVehicle] = []
        for (index, vehicle) in VehicleCatalog.activeVehicles.enumerated() {
            let assignedSlotID = profile.garageSlotAssignments[vehicle.id]
            let slot = slots.first(where: { $0.id == assignedSlotID })
                ?? slots[index % slots.count]
            updated.append(GarageParkedVehicle(vehicleID: vehicle.id, slot: slot))
        }
        parkedVehicles = updated
        if let target = computeCameraTarget(for: selectedVehicleID) {
            activeCameraTarget = target
            onCameraTargetChanged?(target)
        }
    }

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

    func assignSlot(vehicleID: String, slotID: String) {
        guard let slot = GarageSlot.extendedSlots.first(where: { $0.id == slotID }),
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
