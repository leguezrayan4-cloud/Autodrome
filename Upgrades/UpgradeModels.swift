import Foundation
import SceneKit

/// Catégories d'améliorations mécaniques ayant un impact réel sur la conduite.
enum UpgradeCategory: String, Codable, CaseIterable, Identifiable {
    case engine
    case intakeTurbo
    case transmission
    case brakes
    case suspension
    case tires
    case weightReduction

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .engine: return "Moteur"
        case .intakeTurbo: return "Admission & Turbo"
        case .transmission: return "Transmission"
        case .brakes: return "Freins"
        case .suspension: return "Suspensions"
        case .tires: return "Pneus"
        case .weightReduction: return "Allègement"
        }
    }

    static let maxLevel = 5
}

/// Niveaux d'améliorations équipés sur une voiture donnée (0 à 5 par catégorie).
struct VehicleUpgradeLoadout: Codable, Equatable {
    var levels: [String: Int]

    init(levels: [String: Int] = [:]) {
        self.levels = levels
    }

    func level(for category: UpgradeCategory) -> Int {
        min(max(levels[category.rawValue] ?? 0, 0), UpgradeCategory.maxLevel)
    }

    mutating func setLevel(_ level: Int, for category: UpgradeCategory) {
        levels[category.rawValue] = min(max(level, 0), UpgradeCategory.maxLevel)
    }

    static let stock = VehicleUpgradeLoadout()
}

/// Paramètres physiques finaux réellement appliqués à `SCNPhysicsVehicle`.
struct ComputedVehiclePhysics: Equatable {
    let massKg: CGFloat
    let engineForce: CGFloat
    let brakingForce: CGFloat
    let suspensionStiffness: CGFloat
    let suspensionCompression: CGFloat
    let suspensionDamping: CGFloat
    let maxSuspensionTravel: CGFloat
    let frictionSlip: CGFloat
    let wheelRadius: CGFloat
    let frontAxleZ: Float
    let rearAxleZ: Float
    let trackHalfWidth: Float
    let maxSteeringAngleRad: Float

    static func compute(base: VehicleBasePhysics, loadout: VehicleUpgradeLoadout) -> ComputedVehiclePhysics {
        let engineLvl = CGFloat(loadout.level(for: .engine))
        let turboLvl = CGFloat(loadout.level(for: .intakeTurbo))
        let transLvl = CGFloat(loadout.level(for: .transmission))
        let brakeLvl = CGFloat(loadout.level(for: .brakes))
        let suspLvl = CGFloat(loadout.level(for: .suspension))
        let tireLvl = CGFloat(loadout.level(for: .tires))
        let weightLvl = CGFloat(loadout.level(for: .weightReduction))

        let powerMultiplier = 1.0 + engineLvl * 0.08 + turboLvl * 0.06 + transLvl * 0.03
        let brakeMultiplier = 1.0 + brakeLvl * 0.11
        let suspMultiplier = 1.0 + suspLvl * 0.08
        let gripMultiplier = 1.0 + tireLvl * 0.07
        let massMultiplier = max(0.75, 1.0 - weightLvl * 0.035)

        return ComputedVehiclePhysics(
            massKg: base.massKg * massMultiplier,
            engineForce: base.baseEngineForce * powerMultiplier,
            brakingForce: base.baseBrakingForce * brakeMultiplier,
            suspensionStiffness: base.suspensionStiffness * suspMultiplier,
            suspensionCompression: base.suspensionCompression * (1.0 + suspLvl * 0.04),
            suspensionDamping: base.suspensionDamping * (1.0 + suspLvl * 0.05),
            maxSuspensionTravel: max(0.14, base.maxSuspensionTravel - suspLvl * 0.012),
            frictionSlip: base.baseFrictionSlip * gripMultiplier,
            wheelRadius: base.wheelRadius,
            frontAxleZ: base.frontAxleZ,
            rearAxleZ: base.rearAxleZ,
            trackHalfWidth: base.trackHalfWidth,
            maxSteeringAngleRad: base.maxSteeringAngleRad
        )
    }
}
