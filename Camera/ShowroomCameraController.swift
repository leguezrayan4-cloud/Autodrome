import Foundation
import SceneKit

/// Contrôleur de caméra physique pour le showroom et le lobby du garage 3D.
///
/// Gère les transitions fluides entre véhicules, les angles d'inspection,
/// l'orbite manuelle à un doigt, le zoom pincement, l'exploration libre
/// (sans avatar) et la rotation lente de vitrine.
final class ShowroomCameraController {
    static let cameraNodeName = "garageLobbyCamera"

    private let cameraNode: SCNNode
    private let lookAtNode: SCNNode
    private let moveActionKey = "showroomCameraTransition"
    private let orbitActionKey = "showroomCameraIdleOrbit"

    private var activeIdleOrbitSpeed: Float?
    private var currentLookAt: SCNVector3
    private var orbitRadius: Float = 5.2
    private var orbitAzimuth: Float = 0.6
    private var orbitElevation: Float = 0.24

    private let minRadius: Float = 2.4
    private let maxRadius: Float = 9.8
    private let minElevation: Float = 0.08
    private let maxElevation: Float = 1.18

    // Bornes physiques du showroom pour le déplacement libre sans clipping mural.
    private let roomMinX: Float = -11.4
    private let roomMaxX: Float = 11.4
    private let roomMinY: Float = 0.45
    private let roomMaxY: Float = 4.95
    private let roomMinZ: Float = -7.0
    private let roomMaxZ: Float = 11.0

    init(scene: SCNScene, initialTarget: GarageCameraTarget) {
        let camera = SCNCamera()
        camera.fieldOfView = initialTarget.fieldOfView
        camera.zNear = 0.08
        camera.zFar = 140
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.18
        camera.bloomIntensity = 0.18
        camera.bloomThreshold = 1.1

        let camNode = SCNNode()
        camNode.name = Self.cameraNodeName
        camNode.camera = camera
        camNode.position = initialTarget.cameraWorldPosition

        let targetNode = SCNNode()
        targetNode.name = "garageLobbyCameraLookAt"
        targetNode.position = initialTarget.lookAtWorldPosition

        let constraint = SCNLookAtConstraint(target: targetNode)
        constraint.isGimbalLockEnabled = true
        camNode.constraints = [constraint]

        scene.rootNode.addChildNode(targetNode)
        scene.rootNode.addChildNode(camNode)

        self.cameraNode = camNode
        self.lookAtNode = targetNode
        self.currentLookAt = initialTarget.lookAtWorldPosition
        syncSphericalCoordinates(from: initialTarget.cameraWorldPosition, lookAt: initialTarget.lookAtWorldPosition)
    }

    var node: SCNNode { cameraNode }

    func transition(to target: GarageCameraTarget, duration: TimeInterval = 0.95) {
        cameraNode.removeAction(forKey: moveActionKey)
        cancelIdleOrbitTracking()
        lookAtNode.removeAction(forKey: moveActionKey)

        currentLookAt = target.lookAtWorldPosition
        syncSphericalCoordinates(from: target.cameraWorldPosition, lookAt: target.lookAtWorldPosition)

        let moveCamera = SCNAction.move(to: target.cameraWorldPosition, duration: duration)
        moveCamera.timingMode = .easeInEaseOut

        let moveLookAt = SCNAction.move(to: target.lookAtWorldPosition, duration: duration)
        moveLookAt.timingMode = .easeInEaseOut

        let startFOV = cameraNode.camera?.fieldOfView ?? target.fieldOfView
        let endFOV = target.fieldOfView
        let fovAction = SCNAction.customAction(duration: duration) { [weak self] _, elapsed in
            guard let camera = self?.cameraNode.camera else { return }
            let t = min(max(Double(elapsed) / max(duration, 0.001), 0), 1)
            let eased = t * t * (3 - 2 * t)
            camera.fieldOfView = startFOV + (endFOV - startFOV) * CGFloat(eased)
        }

        cameraNode.runAction(.group([moveCamera, fovAction]), forKey: moveActionKey)
        lookAtNode.runAction(moveLookAt, forKey: moveActionKey)
    }

    func snap(to target: GarageCameraTarget) {
        cameraNode.removeAction(forKey: moveActionKey)
        cancelIdleOrbitTracking()
        lookAtNode.removeAction(forKey: moveActionKey)

        cameraNode.position = target.cameraWorldPosition
        lookAtNode.position = target.lookAtWorldPosition
        cameraNode.camera?.fieldOfView = target.fieldOfView
        currentLookAt = target.lookAtWorldPosition
        syncSphericalCoordinates(from: target.cameraWorldPosition, lookAt: target.lookAtWorldPosition)
    }

    /// Rotation orbitale fluide à un doigt autour du point d'attention actuel.
    func applyOrbitDelta(deltaX: Float, deltaY: Float) {
        cameraNode.removeAction(forKey: moveActionKey)
        cancelIdleOrbitTracking()
        lookAtNode.removeAction(forKey: moveActionKey)

        orbitAzimuth -= deltaX * 0.0068
        orbitElevation = min(max(orbitElevation + deltaY * 0.0048, minElevation), maxElevation)
        updateCameraPositionFromOrbit()
    }

    /// Déplacement libre dans le showroom 3D (sans avatar), borné par l'architecture.
    func applyFreeMove(forward: Float, strafe: Float, vertical: Float = 0) {
        cameraNode.removeAction(forKey: moveActionKey)
        cancelIdleOrbitTracking()
        lookAtNode.removeAction(forKey: moveActionKey)

        let dirX = currentLookAt.x - cameraNode.position.x
        let dirZ = currentLookAt.z - cameraNode.position.z
        let len = max(sqrt(dirX * dirX + dirZ * dirZ), 0.001)
        let fx = dirX / len
        let fz = dirZ / len
        let rx = -fz
        let rz = fx

        let stepX = fx * forward + rx * strafe
        let stepZ = fz * forward + rz * strafe

        let newCamX = min(max(cameraNode.position.x + stepX, roomMinX), roomMaxX)
        let newCamY = min(max(cameraNode.position.y + vertical, roomMinY), roomMaxY)
        let newCamZ = min(max(cameraNode.position.z + stepZ, roomMinZ), roomMaxZ)

        let appliedX = newCamX - cameraNode.position.x
        let appliedY = newCamY - cameraNode.position.y
        let appliedZ = newCamZ - cameraNode.position.z

        cameraNode.position = SCNVector3(newCamX, newCamY, newCamZ)
        currentLookAt = SCNVector3(
            currentLookAt.x + appliedX,
            max(0.25, currentLookAt.y + appliedY),
            currentLookAt.z + appliedZ
        )
        lookAtNode.position = currentLookAt
        syncSphericalCoordinates(from: cameraNode.position, lookAt: currentLookAt)
    }

    func applyZoomScale(_ scale: Float) {
        guard scale > 0.001 else { return }
        cameraNode.removeAction(forKey: moveActionKey)
        cancelIdleOrbitTracking()

        orbitRadius = min(max(orbitRadius / scale, minRadius), maxRadius)
        updateCameraPositionFromOrbit()
    }

    /// Rotation lente continue pour le fond 3D vivant du menu principal (idempotente).
    func startIdleOrbit(speedRadPerSec: Float = 0.14) {
        if activeIdleOrbitSpeed == speedRadPerSec {
            return
        }
        activeIdleOrbitSpeed = speedRadPerSec
        cameraNode.removeAction(forKey: orbitActionKey)
        let action = SCNAction.repeatForever(
            SCNAction.customAction(duration: 10.0) { [weak self] _, _ in
                guard let self else { return }
                self.orbitAzimuth += speedRadPerSec / 60.0
                self.updateCameraPositionFromOrbit()
            }
        )
        cameraNode.runAction(action, forKey: orbitActionKey)
    }

    func stopIdleOrbit() {
        cancelIdleOrbitTracking()
    }

    private func cancelIdleOrbitTracking() {
        activeIdleOrbitSpeed = nil
        cameraNode.removeAction(forKey: orbitActionKey)
    }

    private func syncSphericalCoordinates(from position: SCNVector3, lookAt: SCNVector3) {
        let dx = position.x - lookAt.x
        let dy = position.y - lookAt.y
        let dz = position.z - lookAt.z
        let radius = max(sqrt(dx * dx + dy * dy + dz * dz), 0.1)
        orbitRadius = radius
        orbitAzimuth = atan2(dx, dz)
        orbitElevation = min(max(asin(min(max(dy / radius, -0.98), 0.98)), minElevation), maxElevation)
    }

    private func updateCameraPositionFromOrbit() {
        let cosElev = cos(orbitElevation)
        let x = min(max(currentLookAt.x + orbitRadius * cosElev * sin(orbitAzimuth), roomMinX), roomMaxX)
        let y = min(max(currentLookAt.y + orbitRadius * sin(orbitElevation), 0.35), roomMaxY)
        let z = min(max(currentLookAt.z + orbitRadius * cosElev * cos(orbitAzimuth), roomMinZ), roomMaxZ)

        cameraNode.position = SCNVector3(x, y, z)
        lookAtNode.position = currentLookAt
    }
}
