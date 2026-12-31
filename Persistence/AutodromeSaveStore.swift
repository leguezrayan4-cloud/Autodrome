import Foundation

/// Sauvegarde de personnalisation visuelle par véhicule.
struct VehicleCustomizationSnapshot: Codable, Equatable {
    var paintHex: String?
    var paintFinish: String?
    var paintBrightness: Double?
    var wheelStyleID: String?
    var wheelFinishHex: String?
    var caliperColorHex: String?
    var glassTintOpacity: Double?
    var rideHeightOffset: Double?
    var underglowEnabled: Bool?
    var underglowColorHex: String?
    var spoilerEnabled: Bool?
}

/// Profil global AUTODROME persisté indépendamment des positions de conduite.
///
/// Rétro-compatible avec le schéma v1 grâce à un décodage `decodeIfPresent`.
struct AutodromeProfileSave: Codable, Equatable {
    static let currentSchemaVersion = 2

    var schemaVersion: Int
    var garageTier: GarageTier
    var activeVehicleID: String
    var garageSlotAssignments: [String: String]
    var vehicleUpgrades: [String: VehicleUpgradeLoadout]
    var vehicleCustomizations: [String: VehicleCustomizationSnapshot]

    // Nouveaux champs Phase 2
    var balance: Int
    var playerLevel: Int
    var playerExperience: Int
    var activeGarageID: String
    var garages: [GarageProperty]
    var ownedVehicles: [OwnedVehicleRecord]
    var transactions: [EconomyTransaction]

    enum CodingKeys: String, CodingKey {
        case schemaVersion
        case garageTier
        case activeVehicleID
        case garageSlotAssignments
        case vehicleUpgrades
        case vehicleCustomizations
        case balance
        case playerLevel
        case playerExperience
        case activeGarageID
        case garages
        case ownedVehicles
        case transactions
    }

    init(
        schemaVersion: Int,
        garageTier: GarageTier,
        activeVehicleID: String,
        garageSlotAssignments: [String: String],
        vehicleUpgrades: [String: VehicleUpgradeLoadout],
        vehicleCustomizations: [String: VehicleCustomizationSnapshot],
        balance: Int,
        playerLevel: Int,
        playerExperience: Int,
        activeGarageID: String,
        garages: [GarageProperty],
        ownedVehicles: [OwnedVehicleRecord],
        transactions: [EconomyTransaction]
    ) {
        self.schemaVersion = schemaVersion
        self.garageTier = garageTier
        self.activeVehicleID = activeVehicleID
        self.garageSlotAssignments = garageSlotAssignments
        self.vehicleUpgrades = vehicleUpgrades
        self.vehicleCustomizations = vehicleCustomizations
        self.balance = balance
        self.playerLevel = playerLevel
        self.playerExperience = playerExperience
        self.activeGarageID = activeGarageID
        self.garages = garages
        self.ownedVehicles = ownedVehicles
        self.transactions = transactions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = Self.makeDefault()

        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        garageTier = try c.decodeIfPresent(GarageTier.self, forKey: .garageTier) ?? fallback.garageTier
        activeVehicleID = try c.decodeIfPresent(String.self, forKey: .activeVehicleID) ?? fallback.activeVehicleID
        garageSlotAssignments = try c.decodeIfPresent([String: String].self, forKey: .garageSlotAssignments) ?? fallback.garageSlotAssignments
        vehicleUpgrades = try c.decodeIfPresent([String: VehicleUpgradeLoadout].self, forKey: .vehicleUpgrades) ?? [:]
        vehicleCustomizations = try c.decodeIfPresent([String: VehicleCustomizationSnapshot].self, forKey: .vehicleCustomizations) ?? [:]

        balance = try c.decodeIfPresent(Int.self, forKey: .balance) ?? fallback.balance
        playerLevel = try c.decodeIfPresent(Int.self, forKey: .playerLevel) ?? fallback.playerLevel
        playerExperience = try c.decodeIfPresent(Int.self, forKey: .playerExperience) ?? fallback.playerExperience
        activeGarageID = try c.decodeIfPresent(String.self, forKey: .activeGarageID) ?? fallback.activeGarageID
        garages = try c.decodeIfPresent([GarageProperty].self, forKey: .garages) ?? fallback.garages
        ownedVehicles = try c.decodeIfPresent([OwnedVehicleRecord].self, forKey: .ownedVehicles) ?? fallback.ownedVehicles
        transactions = try c.decodeIfPresent([EconomyTransaction].self, forKey: .transactions) ?? []
    }

    static func makeDefault() -> AutodromeProfileSave {
        let slots = GarageSlot.starterSlots
        var assignments: [String: String] = [:]
        for (index, vehicle) in VehicleCatalog.activeVehicles.enumerated() {
            assignments[vehicle.id] = slots[index % slots.count].id
        }

        // Le joueur démarre avec la Corvette C8 dans le Showroom Privé et un budget de départ réaliste.
        let starterSpec = VehicleCatalog.activeVehicles.first
        let starterID = starterSpec?.id ?? "corvette-c8-stingray"
        let defaultGarages = GarageProperty.defaults
        let primaryGarageID = defaultGarages[0].id

        let starterRecord = OwnedVehicleRecord(
            instanceID: UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID(),
            vehicleSpecID: starterID,
            garageID: primaryGarageID,
            slotID: slots[0].id,
            mileageKm: 12.4,
            condition: .mint,
            upgrades: .stock,
            tuning: .balanced,
            customization: VehicleCustomizationSnapshot(),
            purchasePrice: EconomyConfig.vehiclePrice(for: starterID),
            acquiredAt: Date()
        )

        return AutodromeProfileSave(
            schemaVersion: currentSchemaVersion,
            garageTier: .starterShowroom,
            activeVehicleID: starterID,
            garageSlotAssignments: assignments,
            vehicleUpgrades: [:],
            vehicleCustomizations: [:],
            balance: EconomyConfig.startingBalance,
            playerLevel: EconomyConfig.startingLevel,
            playerExperience: 0,
            activeGarageID: primaryGarageID,
            garages: defaultGarages,
            ownedVehicles: [starterRecord],
            transactions: []
        )
    }
}

/// Stockage persistant pour le garage, la collection, l'économie, les améliorations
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
        let profile = loadProfile()
        if let owned = profile.ownedVehicles.first(where: { $0.vehicleSpecID == vehicleID }) {
            return owned.upgrades
        }
        return profile.vehicleUpgrades[vehicleID] ?? .stock
    }

    func saveUpgrades(_ loadout: VehicleUpgradeLoadout, for vehicleID: String) {
        var profile = loadProfile()
        profile.vehicleUpgrades[vehicleID] = loadout
        if let idx = profile.ownedVehicles.firstIndex(where: { $0.vehicleSpecID == vehicleID }) {
            profile.ownedVehicles[idx].upgrades = loadout
        }
        saveProfile(profile)
    }

    func customization(for vehicleID: String) -> VehicleCustomizationSnapshot {
        let profile = loadProfile()
        if let owned = profile.ownedVehicles.first(where: { $0.vehicleSpecID == vehicleID }) {
            return owned.customization
        }
        return profile.vehicleCustomizations[vehicleID] ?? VehicleCustomizationSnapshot()
    }

    func saveCustomization(_ snapshot: VehicleCustomizationSnapshot, for vehicleID: String) {
        var profile = loadProfile()
        profile.vehicleCustomizations[vehicleID] = snapshot
        if let idx = profile.ownedVehicles.firstIndex(where: { $0.vehicleSpecID == vehicleID }) {
            profile.ownedVehicles[idx].customization = snapshot
        }
        saveProfile(profile)
    }
}
