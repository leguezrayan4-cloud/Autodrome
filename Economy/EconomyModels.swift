import Foundation

/// Formatage cohérent des montants en jeu.
enum CurrencyFormatter {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.maximumFractionDigits = 0
        return f
    }()

    static func format(_ amount: Int) -> String {
        let formatted = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return "\(formatted) €"
    }
}

/// Type de transaction financière persistée dans l'historique du joueur.
enum EconomyTransactionKind: String, Codable {
    case vehiclePurchase
    case vehicleSale
    case upgradePurchase
    case customization
    case maintenance
    case garagePurchase
    case garageUpgrade
    case reward
}

/// Entrée d'historique financier.
struct EconomyTransaction: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let kind: EconomyTransactionKind
    let label: String
    /// Positif pour un gain/vente, négatif pour une dépense.
    let amountDelta: Int
}

/// Paramètres centraux de l'économie progressive d'AUTODROME.
enum EconomyConfig {
    static let startingBalance = 180_000
    static let startingLevel = 1
    static let resaleRatio = 0.70

    static func vehiclePrice(for vehicleID: String) -> Int {
        switch vehicleID {
        case "corvette-c8-stingray": return 95_000
        case "lexus-lfa": return 480_000
        case "mclaren-solus-gt": return 2_800_000
        default: return 120_000
        }
    }

    static func requiredLevel(for vehicleID: String) -> Int {
        switch vehicleID {
        case "corvette-c8-stingray": return 1
        case "lexus-lfa": return 3
        case "mclaren-solus-gt": return 8
        default: return 1
        }
    }

    static func resaleValue(for purchasePrice: Int, conditionAverage: Double) -> Int {
        let conditionFactor = 0.6 + 0.4 * min(max(conditionAverage, 0.0), 1.0)
        return max(5_000, Int((Double(purchasePrice) * resaleRatio * conditionFactor).rounded()))
    }

    static func upgradeCost(category: UpgradeCategory, targetLevel: Int, baseVehiclePrice: Int) -> Int {
        let baseFactor: Double
        switch category {
        case .engine, .intakeTurbo: baseFactor = 0.045
        case .transmission, .differential: baseFactor = 0.032
        case .suspension, .brakes: baseFactor = 0.025
        case .tires, .weightReduction, .ecuTuning: baseFactor = 0.022
        }
        let levelMultiplier = pow(1.45, Double(max(targetLevel - 1, 0)))
        let raw = max(1_500.0, Double(baseVehiclePrice) * baseFactor * levelMultiplier)
        return Int((raw / 100.0).rounded() * 100.0)
    }

    static func maintenanceCost(for condition: VehicleCondition, baseVehiclePrice: Int) -> Int {
        let missing = max(0.0, 1.0 - condition.average)
        if missing < 0.005 { return 0 }
        let raw = max(300.0, Double(baseVehiclePrice) * 0.06 * missing)
        return Int((raw / 50.0).rounded() * 50.0)
    }
}

/// État mécanique individuel d'un véhicule (0.0 = usé, 1.0 = neuf).
struct VehicleCondition: Codable, Equatable {
    var engine: Double = 1.0
    var brakes: Double = 1.0
    var tires: Double = 1.0
    var body: Double = 1.0

    var average: Double {
        (engine + brakes + tires + body) / 4.0
    }

    static let mint = VehicleCondition(engine: 1.0, brakes: 1.0, tires: 1.0, body: 1.0)
}

/// Exemplaire unique d'une voiture possédée par le joueur.
///
/// Deux exemplaires du même modèle conservent des identifiants, des garages,
/// des améliorations et une personnalisation totalement indépendants.
struct OwnedVehicleRecord: Identifiable, Codable, Equatable {
    let instanceID: UUID
    var id: UUID { instanceID }
    let vehicleSpecID: String
    var garageID: String
    var slotID: String
    var mileageKm: Double
    var condition: VehicleCondition
    var upgrades: VehicleUpgradeLoadout
    var tuning: VehicleDrivingTuning
    var customization: VehicleCustomizationSnapshot
    var purchasePrice: Int
    var acquiredAt: Date
}
