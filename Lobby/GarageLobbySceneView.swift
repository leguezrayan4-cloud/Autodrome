import SceneKit
import SwiftUI

/// Intègre la scène 3D du showroom/garage et synchronise le déplacement physique
/// de la caméra, l'orbite tactile à un doigt, le zoom pincement, l'exploration
/// libre et les interactions véhicule.
///
/// Préserve intégralement les optimisations de chargement asynchrone,
/// de cache partagé (`VehicleModelCache.shared`) et de suspension du rendu
/// (`suspendRendering`) introduites lors de la Phase 1.
struct GarageLobbySceneView: UIViewRepresentable {
    let parkedVehicles: [GarageParkedVehicle]
    let selectedVehicleID: String?
    let cameraTarget: GarageCameraTarget?
    var showroomController: VehicleShowroomController?
    var allowsOrbitGestures: Bool = true
    var idleOrbit: Bool = false
    var suspendRendering: Bool = false
    var customizationPreview: VehicleCustomizationSnapshot?
    let onLoadErrors: ([String]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.032, green: 0.036, blue: 0.046, alpha: 1.0)
        view.antialiasingMode = GraphicsQualityPreference.current().antialiasingMode
        view.preferredFramesPerSecond = GraphicsQualityPreference.current().targetFPS
        view.allowsCameraControl = false
        view.rendersContinuously = !suspendRendering

        if allowsOrbitGestures {
            let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            view.addGestureRecognizer(pan)

            let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
            view.addGestureRecognizer(pinch)
        }

        context.coordinator.pendingIdleOrbit = idleOrbit
        context.coordinator.pendingCameraTarget = cameraTarget
        context.coordinator.pendingSelectedVehicleID = selectedVehicleID
        context.coordinator.pendingParkedVehicleForFallback = parkedVehicles.first
        context.coordinator.pendingCustomization = customizationPreview
        context.coordinator.showroomController = showroomController

        let requestedVehicles = parkedVehicles
        let coordinator = context.coordinator
        DispatchQueue.global(qos: .userInitiated).async { [weak coordinator, weak view] in
            let built = GarageSceneBuilder.buildScene(parkedVehicles: requestedVehicles)

            DispatchQueue.main.async {
                guard let coordinator, let view, !coordinator.isDismantled else { return }
                coordinator.apply(built: built, to: view, onLoadErrors: onLoadErrors)
            }
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.rendersContinuously = !suspendRendering
        context.coordinator.showroomController = showroomController

        guard context.coordinator.isSceneReady else {
            context.coordinator.pendingIdleOrbit = idleOrbit
            context.coordinator.pendingCameraTarget = cameraTarget
            context.coordinator.pendingSelectedVehicleID = selectedVehicleID
            context.coordinator.pendingCustomization = customizationPreview
            return
        }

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

        // Application en direct des personnalisations (clones de matériaux uniquement)
        if let preview = customizationPreview,
           let activeID = selectedVehicleID ?? cameraTarget?.vehicleID,
           let node = context.coordinator.carNodes[activeID] {
            if context.coordinator.lastAppliedCustomization != preview || context.coordinator.lastCustomizedVehicleID != activeID {
                context.coordinator.lastAppliedCustomization = preview
                context.coordinator.lastCustomizedVehicleID = activeID
                let baseY = context.coordinator.baseCarY[activeID] ?? node.position.y
                VehicleCustomizationApplier.apply(preview, to: node, basePositionY: baseY)
            }
        }

        if suspendRendering {
            context.coordinator.cameraController?.stopIdleOrbit()
        } else if idleOrbit {
            context.coordinator.cameraController?.startIdleOrbit(speedRadPerSec: 0.14)
        } else {
            context.coordinator.cameraController?.stopIdleOrbit()
        }

        // Synchronise le contrôleur de déplacement libre si actif
        if let controller = context.coordinator.cameraController {
            context.coordinator.onControllerReady?(controller)
        }
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.isDismantled = true
        uiView.rendersContinuously = false
        coordinator.cameraController?.stopIdleOrbit()
        uiView.gestureRecognizers?.forEach { uiView.removeGestureRecognizer($0) }
        uiView.scene = nil
    }

    final class Coordinator: NSObject {
        var cameraController: ShowroomCameraController?
        var carNodes: [String: SCNNode] = [:]
        var baseCarY: [String: Float] = [:]
        var lastTarget: GarageCameraTarget?
        var lastVehicleID: String?
        var showroomController: VehicleShowroomController?
        var onControllerReady: ((ShowroomCameraController) -> Void)?

        var lastAppliedCustomization: VehicleCustomizationSnapshot?
        var lastCustomizedVehicleID: String?

        private(set) var isSceneReady = false
        var isDismantled = false

        var pendingIdleOrbit = false
        var pendingCameraTarget: GarageCameraTarget?
        var pendingSelectedVehicleID: String?
        var pendingParkedVehicleForFallback: GarageParkedVehicle?
        var pendingCustomization: VehicleCustomizationSnapshot?

        private var lastPanTranslation: CGPoint = .zero

        func apply(
            built: (scene: SCNScene, carNodes: [String: SCNNode], errors: [String]),
            to view: SCNView,
            onLoadErrors: ([String]) -> Void
        ) {
            view.scene = built.scene
            carNodes = built.carNodes
            for (id, node) in built.carNodes {
                baseCarY[id] = node.position.y
            }

            if !built.errors.isEmpty {
                onLoadErrors(built.errors)
            }

            let fallbackTarget: GarageCameraTarget? = {
                if let firstParked = pendingParkedVehicleForFallback,
                   let firstSpec = VehicleCatalog.spec(for: firstParked.vehicleID) {
                    return GarageCameraTarget.build(for: firstSpec, in: firstParked.slot)
                }
                guard let firstVehicle = VehicleCatalog.activeVehicles.first,
                      let firstSlot = GarageSlot.starterSlots.first else {
                    return nil
                }
                return GarageCameraTarget.build(for: firstVehicle, in: firstSlot)
            }()

            if let initialTarget = pendingCameraTarget ?? fallbackTarget {
                let cameraController = ShowroomCameraController(scene: built.scene, initialTarget: initialTarget)
                view.pointOfView = cameraController.node
                self.cameraController = cameraController
                lastTarget = initialTarget
                lastVehicleID = initialTarget.vehicleID
                if pendingIdleOrbit {
                    cameraController.startIdleOrbit(speedRadPerSec: 0.14)
                }
                onControllerReady?(cameraController)
            }

            if let activeID = pendingSelectedVehicleID ?? pendingCameraTarget?.vehicleID,
               let node = built.carNodes[activeID],
               let spec = VehicleCatalog.spec(for: activeID) {
                showroomController?.bind(carNode: node, spec: spec)
                if let preview = pendingCustomization {
                    let baseY = baseCarY[activeID] ?? node.position.y
                    VehicleCustomizationApplier.apply(preview, to: node, basePositionY: baseY)
                    lastAppliedCustomization = preview
                    lastCustomizedVehicleID = activeID
                }
            }

            isSceneReady = true
        }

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

/// Préférence graphique persistée (iOS 16+) lue par `GarageLobbySceneView`.
enum GraphicsQualityPreference: String, CaseIterable, Identifiable {
    case eco
    case balanced
    case high

    static let storageKey = "autodrome.graphics.quality"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .eco: return "Économique (30 FPS)"
        case .balanced: return "Équilibré (60 FPS)"
        case .high: return "Élevé (MSAA 4×)"
        }
    }

    var targetFPS: Int {
        switch self {
        case .eco: return 30
        case .balanced, .high: return 60
        }
    }

    var antialiasingMode: SCNAntialiasingMode {
        switch self {
        case .eco: return .none
        case .balanced: return .multisampling2X
        case .high: return .multisampling4X
        }
    }

    static func current() -> GraphicsQualityPreference {
        guard let raw = UserDefaults.standard.string(forKey: storageKey),
              let value = GraphicsQualityPreference(rawValue: raw) else {
            return .balanced
        }
        return value
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    }
}
