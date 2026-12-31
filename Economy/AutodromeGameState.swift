import Combine
import Foundation

/// État global partagé d'AUTODROME (économie, progression, collection,
/// garages multiples, atelier, personnalisation).
///
/// Synchronisé de façon atomique avec `AutodromeSaveStore` pour que chaque
/// modification soit immédiatement persistée entre deux lancements.
final class AutodromeGameState: ObservableObject {
    static let shared = AutodromeGameState()

    @Published private(set) var balance: Int
    @Published private(set) var level: Int
    @Published private(set) var experience: Int
    @Published private(set) var ownedVehicles: [OwnedVehicleRecord]
    @Published private(set) var garages: [GarageProperty]
    @Published private(set) var transactions: [EconomyTransaction]
    @Published private(set) var activeGarageID: String
    @Published private(set) var lastActionMessage: String?

    private let saveStore: AutodromeSaveStore

    init(saveStore: AutodromeSaveStore = AutodromeSaveStore()) {
        self.saveStore = saveStore
        let profile = saveStore.loadProfile()
        self.balance = profile.balance
        self.level = profile.playerLevel
        self.experience = profile.playerExperience
        self.ownedVehicles = profile.ownedVehicles
        self.garages = profile.garages
        self.transactions = profile.transactions
        self.activeGarageID = profile.activeGarageID
    }

    // MARK: - Accesseurs

    var activeGarage: GarageProperty? {
        garages.first(where: { $0.id == activeGarageID }) ?? garages.first(where: { $0.isUnlocked })
    }

    func vehicles(in garageID: String) -> [OwnedVehicleRecord] {
        ownedVehicles.filter { $0.garageID == garageID }
    }

    func ownedVehicle(forSpecID specID: String) -> OwnedVehicleRecord? {
        ownedVehicles.first(where: { $0.vehicleSpecID == specID })
    }

    func ownedVehicle(instanceID: UUID) -> OwnedVehicleRecord? {
        ownedVehicles.first(where: { $0.instanceID == instanceID })
    }

    func canAfford(_ amount: Int) -> Bool {
        balance >= amount
    }

    func freeSlotID(in garageID: String) -> String? {
        guard let garage = garages.first(where: { $0.id == garageID && $0.isUnlocked }) else {
            return nil
        }
        let occupied = Set(vehicles(in: garageID).map(\.slotID))
        let availableSlots = GarageSlot.slots(forCapacity: garage.capacity)
        return availableSlots.first(where: { !occupied.contains($0.id) })?.id
    }

    // MARK: - Actions Économie / Concessionnaire

    @discardableResult
    func purchaseVehicle(spec: VehicleSpec, targetGarageID: String? = nil) -> Result<OwnedVehicleRecord, GameActionError> {
        let price = EconomyConfig.vehiclePrice(for: spec.id)
        let reqLevel = EconomyConfig.requiredLevel(for: spec.id)

        guard level >= reqLevel else {
            return .failure(.levelRequired(reqLevel))
        }
        guard balance >= price else {
            return .failure(.insufficientFunds(required: price, available: balance))
        }

        let destinationGarageID: String
        if let requested = targetGarageID, freeSlotID(in: requested) != nil {
            destinationGarageID = requested
        } else if let anyGarage = garages.first(where: { $0.isUnlocked && freeSlotID(in: $0.id) != nil }) {
            destinationGarageID = anyGarage.id
        } else {
            return .failure(.noFreeGarageSlot)
        }

        guard let slotID = freeSlotID(in: destinationGarageID) else {
            return .failure(.noFreeGarageSlot)
        }

        let newRecord = OwnedVehicleRecord(
            instanceID: UUID(),
            vehicleSpecID: spec.id,
            garageID: destinationGarageID,
            slotID: slotID,
            mileageKm: 0,
            condition: .mint,
            upgrades: .stock,
            tuning: .balanced,
            customization: VehicleCustomizationSnapshot(),
            purchasePrice: price,
            acquiredAt: Date()
        )

        balance -= price
        ownedVehicles.append(newRecord)
        addExperience(150)
        recordTransaction(kind: .vehiclePurchase, label: "Achat \(spec.displayName)", amountDelta: -price)
        persist()
        lastActionMessage = "\(spec.displayName) livrée dans votre garage."
        return .success(newRecord)
    }

    @discardableResult
    func sellVehicle(instanceID: UUID) -> Result<Int, GameActionError> {
        guard ownedVehicles.count > 1 else {
            return .failure(.cannotSellLastVehicle)
        }
        guard let index = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else {
            return .failure(.vehicleNotFound)
        }
        let record = ownedVehicles[index]
        let resale = EconomyConfig.resaleValue(
            for: record.purchasePrice,
            conditionAverage: record.condition.average
        )
        let name = VehicleCatalog.spec(for: record.vehicleSpecID)?.displayName ?? record.vehicleSpecID
        ownedVehicles.remove(at: index)
        balance += resale
        recordTransaction(kind: .vehicleSale, label: "Vente \(name)", amountDelta: resale)
        persist()
        lastActionMessage = "\(name) vendue pour \(CurrencyFormatter.format(resale))."
        return .success(resale)
    }

    // MARK: - Garages multiples

    func selectGarage(id: String) {
        guard garages.contains(where: { $0.id == id && $0.isUnlocked }) else { return }
        activeGarageID = id
        persist()
    }

    @discardableResult
    func purchaseGarage(id: String) -> Result<Void, GameActionError> {
        guard let index = garages.firstIndex(where: { $0.id == id }) else {
            return .failure(.garageNotFound)
        }
        guard !garages[index].isUnlocked else {
            return .failure(.alreadyUnlocked)
        }
        let price = garages[index].purchasePrice
        guard balance >= price else {
            return .failure(.insufficientFunds(required: price, available: balance))
        }
        balance -= price
        garages[index].isUnlocked = true
        addExperience(250)
        recordTransaction(kind: .garagePurchase, label: "Garage \(garages[index].name)", amountDelta: -price)
        persist()
        lastActionMessage = "\(garages[index].name) débloqué."
        return .success(())
    }

    @discardableResult
    func upgradeGarage(id: String) -> Result<Void, GameActionError> {
        guard let index = garages.firstIndex(where: { $0.id == id && $0.isUnlocked }) else {
            return .failure(.garageNotFound)
        }
        guard garages[index].capacity < GarageSlot.maxSupportedCapacity else {
            return .failure(.maxLevelReached)
        }
        let cost = garages[index].upgradeCost
        guard balance >= cost else {
            return .failure(.insufficientFunds(required: cost, available: balance))
        }
        balance -= cost
        garages[index].capacity += 1
        garages[index].upgradeLevel += 1
        garages[index].upgradeCost = Int(Double(cost) * 1.65)
        addExperience(100)
        recordTransaction(kind: .garageUpgrade, label: "Extension \(garages[index].name)", amountDelta: -cost)
        persist()
        lastActionMessage = "Capacité de \(garages[index].name) portée à \(garages[index].capacity) places."
        return .success(())
    }

    @discardableResult
    func transferVehicle(instanceID: UUID, toGarageID: String, slotID: String? = nil) -> Result<Void, GameActionError> {
        guard let vehicleIndex = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else {
            return .failure(.vehicleNotFound)
        }
        guard garages.contains(where: { $0.id == toGarageID && $0.isUnlocked }) else {
            return .failure(.garageNotFound)
        }
        let targetSlot = slotID ?? freeSlotID(in: toGarageID)
        guard let resolvedSlot = targetSlot else {
            return .failure(.noFreeGarageSlot)
        }
        let alreadyOccupied = ownedVehicles.contains {
            $0.instanceID != instanceID && $0.garageID == toGarageID && $0.slotID == resolvedSlot
        }
        guard !alreadyOccupied else {
            return .failure(.slotOccupied)
        }
        ownedVehicles[vehicleIndex].garageID = toGarageID
        ownedVehicles[vehicleIndex].slotID = resolvedSlot
        persist()
        // Synchroniser la sélection du garage 3D si le véhicule est dans le garage actif
        GarageSelectionCoordinator.shared.reloadFromStore()
        return .success(())
    }

    // MARK: - Atelier & Améliorations mécaniques

    @discardableResult
    func purchaseUpgrade(instanceID: UUID, category: UpgradeCategory) -> Result<Int, GameActionError> {
        guard let index = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else {
            return .failure(.vehicleNotFound)
        }
        let currentLevel = ownedVehicles[index].upgrades.level(for: category)
        guard currentLevel < UpgradeCategory.maxLevel else {
            return .failure(.maxLevelReached)
        }
        let nextLevel = currentLevel + 1
        let cost = EconomyConfig.upgradeCost(
            category: category,
            targetLevel: nextLevel,
            baseVehiclePrice: ownedVehicles[index].purchasePrice
        )
        guard balance >= cost else {
            return .failure(.insufficientFunds(required: cost, available: balance))
        }

        balance -= cost
        ownedVehicles[index].upgrades.setLevel(nextLevel, for: category)
        let name = VehicleCatalog.spec(for: ownedVehicles[index].vehicleSpecID)?.displayName ?? "Véhicule"
        addExperience(40 * nextLevel)
        recordTransaction(
            kind: .upgradePurchase,
            label: "\(category.displayName) niv. \(nextLevel) (\(name))",
            amountDelta: -cost
        )
        persist()
        return .success(nextLevel)
    }

    func updateTuning(_ tuning: VehicleDrivingTuning, for instanceID: UUID) {
        guard let index = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else { return }
        ownedVehicles[index].tuning = tuning
        persist()
    }

    @discardableResult
    func repairVehicle(instanceID: UUID) -> Result<Int, GameActionError> {
        guard let index = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else {
            return .failure(.vehicleNotFound)
        }
        let cost = EconomyConfig.maintenanceCost(
            for: ownedVehicles[index].condition,
            baseVehiclePrice: ownedVehicles[index].purchasePrice
        )
        guard cost > 0 else { return .success(0) }
        guard balance >= cost else {
            return .failure(.insufficientFunds(required: cost, available: balance))
        }
        balance -= cost
        ownedVehicles[index].condition = .mint
        let name = VehicleCatalog.spec(for: ownedVehicles[index].vehicleSpecID)?.displayName ?? "Véhicule"
        recordTransaction(kind: .maintenance, label: "Entretien complet (\(name))", amountDelta: -cost)
        persist()
        return .success(cost)
    }

    // MARK: - Personnalisation

    @discardableResult
    func applyCustomization(
        _ snapshot: VehicleCustomizationSnapshot,
        cost: Int,
        for instanceID: UUID
    ) -> Result<Void, GameActionError> {
        guard let index = ownedVehicles.firstIndex(where: { $0.instanceID == instanceID }) else {
            return .failure(.vehicleNotFound)
        }
        if cost > 0 {
            guard balance >= cost else {
                return .failure(.insufficientFunds(required: cost, available: balance))
            }
            balance -= cost
            let name = VehicleCatalog.spec(for: ownedVehicles[index].vehicleSpecID)?.displayName ?? "Véhicule"
            recordTransaction(kind: .customization, label: "Personnalisation (\(name))", amountDelta: -cost)
        }
        ownedVehicles[index].customization = snapshot
        persist()
        return .success(())
    }

    // MARK: - Progression & Persistance

    func addExperience(_ points: Int) {
        experience += max(0, points)
        while experience >= xpThreshold(for: level) {
            experience -= xpThreshold(for: level)
            level += 1
        }
    }

    func xpThreshold(for currentLevel: Int) -> Int {
        250 + (currentLevel - 1) * 200
    }

    private func recordTransaction(kind: EconomyTransactionKind, label: String, amountDelta: Int) {
        let tx = EconomyTransaction(id: UUID(), date: Date(), kind: kind, label: label, amountDelta: amountDelta)
        transactions.insert(tx, at: 0)
        if transactions.count > 50 {
            transactions.removeLast(transactions.count - 50)
        }
    }

    private func persist() {
        var profile = saveStore.loadProfile()
        profile.schemaVersion = AutodromeProfileSave.currentSchemaVersion
        profile.balance = balance
        profile.playerLevel = level
        profile.playerExperience = experience
        profile.ownedVehicles = ownedVehicles
        profile.garages = garages
        profile.transactions = transactions
        profile.activeGarageID = activeGarageID

        // Synchronise les dictionnaires de compatibilité Phase 1 (utilisés par DrivingWorldRuntime)
        for vehicle in ownedVehicles {
            profile.vehicleUpgrades[vehicle.vehicleSpecID] = vehicle.upgrades
            profile.vehicleCustomizations[vehicle.vehicleSpecID] = vehicle.customization
            if vehicle.garageID == activeGarageID {
                profile.garageSlotAssignments[vehicle.vehicleSpecID] = vehicle.slotID
            }
        }
        saveStore.saveProfile(profile)
    }
}

enum GameActionError: LocalizedError {
    case insufficientFunds(required: Int, available: Int)
    case levelRequired(Int)
    case noFreeGarageSlot
    case slotOccupied
    case garageNotFound
    case vehicleNotFound
    case cannotSellLastVehicle
    case alreadyUnlocked
    case maxLevelReached

    var errorDescription: String? {
        switch self {
        case .insufficientFunds(let req, let avail):
            return "Solde insuffisant : \(CurrencyFormatter.format(req)) requis (\(CurrencyFormatter.format(avail)) disponibles)."
        case .levelRequired(let lvl):
            return "Niveau \(lvl) requis pour débloquer ce véhicule."
        case .noFreeGarageSlot:
            return "Aucun emplacement libre dans ce garage. Agrandissez-le ou libérez une place."
        case .slotOccupied:
            return "Cet emplacement est déjà occupé."
        case .garageNotFound:
            return "Garage introuvable."
        case .vehicleNotFound:
            return "Véhicule introuvable dans votre collection."
        case .cannotSellLastVehicle:
            return "Vous devez conserver au moins un véhicule dans votre collection."
        case .alreadyUnlocked:
            return "Ce garage est déjà débloqué."
        case .maxLevelReached:
            return "Niveau maximal déjà atteint."
        }
    }
}
