import Foundation
import SceneKit

/// Niveau évolutif du garage physique.
enum GarageTier: String, Codable, CaseIterable, Identifiable {
    case starterShowroom
    case expandedGallery
    case flagshipVault

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .starterShowroom: return "Showroom Privé"
        case .expandedGallery: return "Galerie Moderne"
        case .flagshipVault: return "Collection Prestige"
        }
    }

    var maxSlots: Int {
        switch self {
        case .starterShowroom: return 3
        case .expandedGallery: return 6
        case .flagshipVault: return 10
        }
    }
}

/// Propriété de garage possédable et améliorable par le joueur.
struct GarageProperty: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var districtName: String
    var tier: GarageTier
    var capacity: Int
    var isUnlocked: Bool
    /// Indique honnêtement si l'environnement 3D dédié de ce garage est réellement développé.
    var is3DEnvironmentBuilt: Bool
    var purchasePrice: Int
    var upgradeLevel: Int
    var upgradeCost: Int

    static let defaults: [GarageProperty] = [
        GarageProperty(
            id: "garage-showroom-prive",
            name: "Showroom Privé",
            districtName: "Quartier Central",
            tier: .starterShowroom,
            capacity: 3,
            isUnlocked: true,
            is3DEnvironmentBuilt: true,
            purchasePrice: 0,
            upgradeLevel: 1,
            upgradeCost: 65_000
        ),
        GarageProperty(
            id: "garage-galerie-moderne",
            name: "Galerie Moderne",
            districtName: "Port & Corniche",
            tier: .expandedGallery,
            capacity: 5,
            isUnlocked: false,
            is3DEnvironmentBuilt: false,
            purchasePrice: 240_000,
            upgradeLevel: 1,
            upgradeCost: 95_000
        ),
        GarageProperty(
            id: "garage-collection-prestige",
            name: "Collection Prestige",
            districtName: "Collines Industrielles",
            tier: .flagshipVault,
            capacity: 6,
            isUnlocked: false,
            is3DEnvironmentBuilt: false,
            purchasePrice: 680_000,
            upgradeLevel: 1,
            upgradeCost: 145_000
        )
    ]
}

/// Position et orientation d'un emplacement fixe dans le garage 3D.
struct GarageSlot: Identifiable, Codable, Equatable {
    let id: String
    let displayLabel: String
    let positionX: Double
    let positionY: Double
    let positionZ: Double
    let yaw: Double
    /// Angle de présentation propre à cet emplacement (caméra locale devant la voiture).
    let cameraOffsetX: Double
    let cameraOffsetY: Double
    let cameraOffsetZ: Double
    let cameraLookAtY: Double
    let cameraFOV: Double

    var worldPosition: SCNVector3 {
        SCNVector3(Float(positionX), Float(positionY), Float(positionZ))
    }

    var worldYaw: Float {
        Float(yaw)
    }

    static let maxSupportedCapacity = 6

    /// Disposition par défaut du showroom privé (3 emplacements bien espacés).
    static let starterSlots: [GarageSlot] = [
        GarageSlot(
            id: "slot-center",
            displayLabel: "Emplacement 1",
            positionX: 0.0,
            positionY: 0.0,
            positionZ: -1.5,
            yaw: 0.18,
            cameraOffsetX: 2.85,
            cameraOffsetY: 1.32,
            cameraOffsetZ: 4.55,
            cameraLookAtY: 0.62,
            cameraFOV: 38
        ),
        GarageSlot(
            id: "slot-left",
            displayLabel: "Emplacement 2",
            positionX: -4.8,
            positionY: 0.0,
            positionZ: 0.6,
            yaw: 0.42,
            cameraOffsetX: 2.75,
            cameraOffsetY: 1.28,
            cameraOffsetZ: 4.45,
            cameraLookAtY: 0.60,
            cameraFOV: 38
        ),
        GarageSlot(
            id: "slot-right",
            displayLabel: "Emplacement 3",
            positionX: 4.8,
            positionY: 0.0,
            positionZ: 0.6,
            yaw: -0.42,
            cameraOffsetX: -2.75,
            cameraOffsetY: 1.28,
            cameraOffsetZ: 4.45,
            cameraLookAtY: 0.60,
            cameraFOV: 38
        )
    ]

    /// Emplacements additionnels débloqués lors de l'agrandissement d'un garage.
    static let extendedSlots: [GarageSlot] = starterSlots + [
        GarageSlot(
            id: "slot-rear-left",
            displayLabel: "Emplacement 4",
            positionX: -4.8,
            positionY: 0.0,
            positionZ: -5.2,
            yaw: 0.25,
            cameraOffsetX: 2.6,
            cameraOffsetY: 1.3,
            cameraOffsetZ: 4.4,
            cameraLookAtY: 0.6,
            cameraFOV: 38
        ),
        GarageSlot(
            id: "slot-rear-right",
            displayLabel: "Emplacement 5",
            positionX: 4.8,
            positionY: 0.0,
            positionZ: -5.2,
            yaw: -0.25,
            cameraOffsetX: -2.6,
            cameraOffsetY: 1.3,
            cameraOffsetZ: 4.4,
            cameraLookAtY: 0.6,
            cameraFOV: 38
        ),
        GarageSlot(
            id: "slot-rear-center",
            displayLabel: "Emplacement 6",
            positionX: 0.0,
            positionY: 0.0,
            positionZ: -5.8,
            yaw: 0.0,
            cameraOffsetX: 2.8,
            cameraOffsetY: 1.35,
            cameraOffsetZ: 4.5,
            cameraLookAtY: 0.62,
            cameraFOV: 38
        )
    ]

    static func slots(forCapacity capacity: Int) -> [GarageSlot] {
        Array(extendedSlots.prefix(max(1, min(capacity, extendedSlots.count))))
    }
}

/// Cible physique complète transmise au contrôleur de caméra du garage/lobby.
struct GarageCameraTarget: Equatable {
    let vehicleID: String
    let slotID: String
    let cameraWorldPosition: SCNVector3
    let lookAtWorldPosition: SCNVector3
    let fieldOfView: CGFloat

    static func == (lhs: GarageCameraTarget, rhs: GarageCameraTarget) -> Bool {
        lhs.vehicleID == rhs.vehicleID
            && lhs.slotID == rhs.slotID
            && lhs.fieldOfView == rhs.fieldOfView
            && lhs.cameraWorldPosition.x == rhs.cameraWorldPosition.x
            && lhs.cameraWorldPosition.y == rhs.cameraWorldPosition.y
            && lhs.cameraWorldPosition.z == rhs.cameraWorldPosition.z
            && lhs.lookAtWorldPosition.x == rhs.lookAtWorldPosition.x
            && lhs.lookAtWorldPosition.y == rhs.lookAtWorldPosition.y
            && lhs.lookAtWorldPosition.z == rhs.lookAtWorldPosition.z
    }

    static func build(for vehicle: VehicleSpec, in slot: GarageSlot) -> GarageCameraTarget {
        let yaw = slot.worldYaw + vehicle.defaultCameraPreset.presentationYawOffset
        let cosY = cos(yaw)
        let sinY = sin(yaw)

        let lx = Float(slot.cameraOffsetX)
        let ly = Float(slot.cameraOffsetY)
        let lz = Float(slot.cameraOffsetZ)

        let wx = Float(slot.positionX) + lx * cosY + lz * sinY
        let wy = Float(slot.positionY) + ly
        let wz = Float(slot.positionZ) - lx * sinY + lz * cosY

        let lookAt = SCNVector3(
            Float(slot.positionX),
            Float(slot.positionY) + Float(slot.cameraLookAtY),
            Float(slot.positionZ)
        )

        return GarageCameraTarget(
            vehicleID: vehicle.id,
            slotID: slot.id,
            cameraWorldPosition: SCNVector3(wx, wy, wz),
            lookAtWorldPosition: lookAt,
            fieldOfView: CGFloat(slot.cameraFOV)
        )
    }
}

/// Représente une voiture réellement stationnée dans un emplacement du garage.
struct GarageParkedVehicle: Identifiable, Equatable {
    let vehicleID: String
    let slot: GarageSlot

    var id: String { vehicleID }
}
