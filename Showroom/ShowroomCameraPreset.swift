import Foundation
import SceneKit

/// Angles de présentation et d'inspection disponibles dans le showroom 3D.
enum ShowroomViewpoint: String, CaseIterable, Identifiable {
    case hero
    case profile
    case front
    case rear
    case wheels
    case interior
    case top

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hero: return "Vue 3/4"
        case .profile: return "Profil"
        case .front: return "Avant"
        case .rear: return "Arrière"
        case .wheels: return "Roues"
        case .interior: return "Intérieur"
        case .top: return "Dessus"
        }
    }

    var systemImageName: String {
        switch self {
        case .hero: return "camera.viewfinder"
        case .profile: return "car.side"
        case .front: return "lightbulb.fill"
        case .rear: return "car.rear"
        case .wheels: return "circle.circle"
        case .interior: return "steeringwheel"
        case .top: return "square.grid.2x2"
        }
    }

    /// Calcule la cible caméra monde relative au véhicule et à son emplacement `GarageSlot`.
    func makeCameraTarget(for spec: VehicleSpec, in slot: GarageSlot) -> GarageCameraTarget {
        let yaw = slot.worldYaw + spec.defaultCameraPreset.presentationYawOffset
        let cosY = cos(yaw)
        let sinY = sin(yaw)

        let localOffset: SCNVector3
        let localLookAt: SCNVector3
        let fov: CGFloat

        switch self {
        case .hero:
            return GarageCameraTarget.build(for: spec, in: slot)
        case .profile:
            localOffset = SCNVector3(4.95, 1.05, 0.2)
            localLookAt = SCNVector3(0, 0.58, 0)
            fov = 36
        case .front:
            localOffset = SCNVector3(0.85, 0.92, 4.15)
            localLookAt = SCNVector3(0, 0.52, 1.15)
            fov = 34
        case .rear:
            localOffset = SCNVector3(-1.35, 1.02, -4.25)
            localLookAt = SCNVector3(0, 0.56, -1.05)
            fov = 35
        case .wheels:
            localOffset = SCNVector3(2.35, 0.56, 1.75)
            localLookAt = SCNVector3(0.72, 0.36, 1.25)
            fov = 30
        case .interior:
            localOffset = SCNVector3(0.28, 1.04, -0.35)
            localLookAt = SCNVector3(0.0, 0.86, 1.35)
            fov = 52
        case .top:
            localOffset = SCNVector3(1.15, 5.15, 2.25)
            localLookAt = SCNVector3(0, 0.45, 0)
            fov = 40
        }

        let wx = Float(slot.positionX) + localOffset.x * cosY + localOffset.z * sinY
        let wy = Float(slot.positionY) + localOffset.y
        let wz = Float(slot.positionZ) - localOffset.x * sinY + localOffset.z * cosY

        let lx = Float(slot.positionX) + localLookAt.x * cosY + localLookAt.z * sinY
        let ly = Float(slot.positionY) + localLookAt.y
        let lz = Float(slot.positionZ) - localLookAt.x * sinY + localLookAt.z * cosY

        return GarageCameraTarget(
            vehicleID: spec.id,
            slotID: slot.id,
            cameraWorldPosition: SCNVector3(wx, wy, wz),
            lookAtWorldPosition: SCNVector3(lx, ly, lz),
            fieldOfView: fov
        )
    }
}
