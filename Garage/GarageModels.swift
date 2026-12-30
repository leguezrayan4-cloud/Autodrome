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
}

/// Cible physique complète transmise au futur contrôleur de caméra du garage/lobby.
///
/// La caméra se déplace physiquement vers `worldPosition` (devant la voiture
/// stationnée à son emplacement), sans jamais échanger les modèles au centre.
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

        // Rotation du décalage caméra local vers le repère monde de l'emplacement.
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
