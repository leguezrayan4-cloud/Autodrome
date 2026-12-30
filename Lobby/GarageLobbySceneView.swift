import SceneKit
import SwiftUI

/// Intègre la scène 3D du showroom/garage et synchronise le déplacement physique
/// de la caméra, l'orbite tactile à un doigt, le zoom pincement et les interactions véhicule.
struct GarageLobbySceneView: UIViewRepresentable {
    let parkedVehicles: [GarageParkedVehicle]
    let selectedVehicleID: String?
    let cameraTarget: GarageCameraTarget?
    var showroomController: VehicleShowroomController?
    var allowsOrbitGestures: Bool = true
    var idleOrbit: Bool = false
    let onLoadErrors: ([String]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.032, green: 0.036, blue: 0.046, alpha: 1.0)
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = true
        view.preferredFramesPerSecond = 60
        view.allowsCameraControl = false

        let built = GarageSceneBuilder.buildScene(parkedVehicles: parkedVehicles)
        view.scene = built.scene
        context.coordinator.carNodes = built.carNodes

        if !built.errors.isEmpty {
            DispatchQueue.main.async {
                onLoadErrors(built.errors)
            }
        }

        let fallbackTarget: GarageCameraTarget? = {
            if let firstParked = parkedVehicles.first,
               let firstSpec = VehicleCatalog.spec(for: firstParked.vehicleID) {
                return GarageCameraTarget.build(for: firstSpec, in: firstParked.slot)
            }
            guard let firstVehicle = VehicleCatalog.activeVehicles.first,
                  let firstSlot = GarageSlot.starterSlots.first else {
                return nil
            }
            return GarageCameraTarget.build(for: firstVehicle, in: firstSlot)
        }()

        if let initialTarget = cameraTarget ?? fallbackTarget {
            let cameraController = ShowroomCameraController(scene: built.scene, initialTarget: initialTarget)
            view.pointOfView = cameraController.node
            context.coordinator.cameraController = cameraController
            context.coordinator.lastTarget = initialTarget
            context.coordinator.lastVehicleID = initialTarget.vehicleID
            if idleOrbit {
                cameraController.startIdleOrbit(speedRadPerSec: 0.14)
            }
        }

        if let activeID = selectedVehicleID ?? cameraTarget?.vehicleID,
           let node = built.carNodes[activeID],
           let spec = VehicleCatalog.spec(for: activeID) {
            DispatchQueue.main.async {
                showroomController?.bind(carNode: node, spec: spec)
            }
        }

        if allowsOrbitGestures {
            let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            view.addGestureRecognizer(pan)

            let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
            view.addGestureRecognizer(pinch)
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if let target = cameraTarget, context.coordinator.lastTarget != target {
            let switchedVehicle = context.coordinator.lastVehicleID != target.vehicleID
            context.coordinator.lastTarget = target
            context.coordinator.lastVehicleID = target.vehicleID
            context.coordinator.cameraController?.transition(to: target, duration: switchedVehicle ? 0.95 : 0.72)

            if switchedVehicle {
                ShowroomAudioEngine.shared.playCameraWhoosh()
                if let node = context.coordinator.carNodes[target.vehicleID],
                   let spec = VehicleCatalog.spec(for: target.vehicleID) {
                    DispatchQueue.main.async {
                        showroomController?.bind(carNode: node, spec: spec)
                    }
                }
            }
        }

        if idleOrbit {
            context.coordinator.cameraController?.startIdleOrbit(speedRadPerSec: 0.14)
        } else {
            context.coordinator.cameraController?.stopIdleOrbit()
        }
    }

    final class Coordinator: NSObject {
        var cameraController: ShowroomCameraController?
        var carNodes: [String: SCNNode] = [:]
        var lastTarget: GarageCameraTarget?
        var lastVehicleID: String?
        private var lastPanTranslation: CGPoint = .zero

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let cameraController else { return }
            let translation = gesture.translation(in: gesture.view)
            switch gesture.state {
            case .began:
                lastPanTranslation = translation
            case .changed:
                let dx = Float(translation.x - lastPanTranslation.x)
                let dy = Float(translation.y - lastPanTranslation.y)
                lastPanTranslation = translation
                cameraController.applyOrbitDelta(deltaX: dx, deltaY: dy)
            default:
                lastPanTranslation = .zero
            }
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            guard let cameraController else { return }
            if gesture.state == .changed {
                cameraController.applyZoomScale(Float(gesture.scale))
                gesture.scale = 1.0
            }
        }
    }
}
