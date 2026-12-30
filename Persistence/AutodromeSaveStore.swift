import Foundation

/// Emplacement réservé pour la sauvegarde de personnalisation (Étape 3).
struct VehicleCustomizationSnapshot: Codable, Equatable {
    var paintHex: String?
    var paintFinish: String?
    var paintBrightness: Double?
    var wheelStyleID: String?
    var caliperColorHex: String?
    var glassTintOpacity: Double?
    var rideHeightOffset: Double?
    var underglowEnabled: Bool?
    var underglowColorHex: String?
}

/// Profil global AUTODROME persisté indépendamment des positions de conduite.
struct AutodromeProfileSave: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var garageTier: GarageTier
    var activeVehicleID: String
    /// Associe chaque `vehicleID` à son `GarageSlot.id` sauvegardé.
    var garageSlotAssignments: [String: String]
    var vehicleUpgrades: [String: VehicleUpgradeLoadout]
    var vehicleCustomizations: [String: VehicleCustomizationSnapshot]

    static func makeDefault() -> AutodromeProfileSave {
        let slots = GarageSlot.starterSlots
        var assignments: [String: String] = [:]
        for (index, vehicle) in VehicleCatalog.activeVehicles.enumerated() {
            assignments[vehicle.id] = slots[index % slots.count].id
        }
        return AutodromeProfileSave(
            schemaVersion: currentSchemaVersion,
            garageTier: .starterShowroom,
            activeVehicleID: VehicleCatalog.activeVehicles.first?.id ?? "corvette-c8-stingray",
            garageSlotAssignments: assignments,
            vehicleUpgrades: [:],
            vehicleCustomizations: [:]
        )
    }
}

/// Stockage persistant pour le garage, les emplacements, les améliorations
/// et la personnalisation. Conserve `DrivingSaveStore` intact pour la conduite.
struct AutodromeSaveStore {
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let storageKey = "autodrome.profile.save.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadProfile() -> AutodromeProfileSave {
        guard let data = defaults.data(forKey: storageKey) else {
            return .makeDefault()
        }
        do {
            return try decoder.decode(AutodromeProfileSave.self, from: data)
        } catch {
            return .makeDefault()
        }
    }

    func saveProfile(_ profile: AutodromeProfileSave) {
        guard let data = try? encoder.encode(profile) else { return }
        defaults.set(data, forKey: storageKey)
    }

    func upgrades(for vehicleID: String) -> VehicleUpgradeLoadout {
        loadProfile().vehicleUpgrades[vehicleID] ?? .stock
    }

    func saveUpgrades(_ loadout: VehicleUpgradeLoadout, for vehicleID: String) {
        var profile = loadProfile()
        profile.vehicleUpgrades[vehicleID] = loadout
        saveProfile(profile)
    }

    func customization(for vehicleID: String) -> VehicleCustomizationSnapshot {
        loadProfile().vehicleCustomizations[vehicleID] ?? VehicleCustomizationSnapshot()
    }

    func saveCustomization(_ snapshot: VehicleCustomizationSnapshot, for vehicleID: String) {
        var profile = loadProfile()
        profile.vehicleCustomizations[vehicleID] = snapshot
        saveProfile(profile)
    }
}
