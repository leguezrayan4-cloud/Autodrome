import Foundation
import SceneKit

/// Catégories d'améliorations mécaniques ayant un impact réel sur la conduite.
enum UpgradeCategory: String, Codable, CaseIterable, Identifiable {
    case engine
    case intakeTurbo
    case transmission
    case differential
    case brakes
    case suspension
    case tires
    case weightReduction
    case ecuTuning

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .engine: return "Moteur"
        case .intakeTurbo: return "Admission & Turbo"
        case .transmission: return "Transmission"
        case .differential: return "Différentiel"
        case .brakes: return "Freins"
        case .suspension: return "Suspensions"
        case .tires: return "Pneus"
        case .weightReduction: return "Allègement"
        case .ecuTuning: return "Cartographie ECU"
        }
    }

    var systemImageName: String {
        switch self {
        case .engine: return "engine.combustion"
        case .intakeTurbo: return "wind"
        case .transmission: return "gearshape.2.fill"
        case .differential: return "arrow.triangle.branch"
        case .brakes: return "circle.dotted"
        case .suspension: return "arrow.up.and.down"
        case .tires: return "circle.circle"
        case .weightReduction: return "scalemass"
        case .ecuTuning: return "cpu"
        }
    }

    /// Indique honnêtement si la catégorie agit déjà directement sur `SCNPhysicsVehicle`.
    var affectsCurrentPhysics: Bool {
        switch self {
        case .engine, .intakeTurbo, .transmission, .brakes, .suspension, .tires, .weightReduction, .ecuTuning:
            return true
        case .differential:
            return false
        }
    }

    static let maxLevel = 5
}

/// Réglages fins de conduite sauvegardés par véhicule.
struct VehicleDrivingTuning: Codable, Equatable {
    /// -1.0 (souple / confort) à +1.0 (ferme / piste)
    var suspensionBias: Double = 0.0
    /// -1.0 (arrière) à +1.0 (avant)
    var brakeBias: Double = 0.0
    /// 0.7 (progressif) à 1.3 (direct)
    var steeringRatio: Double = 1.0

    static let balanced = VehicleDrivingTuning()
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

    var totalInstalledLevels: Int {
        UpgradeCategory.allCases.reduce(0) { $0 + level(for: $1) }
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

    static func compute(
        base: VehicleBasePhysics,
        loadout: VehicleUpgradeLoadout,
        tuning: VehicleDrivingTuning = .balanced
    ) -> ComputedVehiclePhysics {
        let engineLvl = CGFloat(loadout.level(for: .engine))
        let turboLvl = CGFloat(loadout.level(for: .intakeTurbo))
        let transLvl = CGFloat(loadout.level(for: .transmission))
        let ecuLvl = CGFloat(loadout.level(for: .ecuTuning))
        let brakeLvl = CGFloat(loadout.level(for: .brakes))
        let suspLvl = CGFloat(loadout.level(for: .suspension))
        let tireLvl = CGFloat(loadout.level(for: .tires))
        let weightLvl = CGFloat(loadout.level(for: .weightReduction))

        let powerMultiplier = 1.0 + engineLvl * 0.08 + turboLvl * 0.06 + transLvl * 0.03 + ecuLvl * 0.035
        let brakeMultiplier = 1.0 + brakeLvl * 0.11
        let suspBiasFactor = CGFloat(1.0 + max(-0.25, min(0.25, tuning.suspensionBias * 0.25)))
        let suspMultiplier = (1.0 + suspLvl * 0.08) * suspBiasFactor
        let gripMultiplier = 1.0 + tireLvl * 0.07
        let massMultiplier = max(0.75, 1.0 - weightLvl * 0.035)
        let steerFactor = Float(max(0.7, min(1.3, tuning.steeringRatio)))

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
            maxSteeringAngleRad: base.maxSteeringAngleRad * steerFactor
        )
    }
}
