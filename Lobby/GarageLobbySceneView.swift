import SceneKit
import SwiftUI

/// Intègre la scène 3D du showroom/garage et synchronise le déplacement physique
/// de la caméra, l'orbite tactile à un doigt, le zoom pincement et les interactions véhicule.
///
/// La construction de la scène (voitures + architecture + éclairage) est
/// effectuée hors du thread principal : `makeUIView` retourne immédiatement
/// une `SCNView` vide, puis la scène lui est assignée dès qu'elle est prête,
/// sur le thread principal. Cela évite tout gel de l'interface pendant la
/// préparation du garage, en particulier au tout premier chargement d'un
/// modèle (le seul moment où le décodage USDZ est réellement coûteux, grâce
/// au cache partagé de `VehicleModelCache`).
struct GarageLobbySceneView: UIViewRepresentable {
    let parkedVehicles: [GarageParkedVehicle]
    let selectedVehicleID: String?
    let cameraTarget: GarageCameraTarget?
    var showroomController: VehicleShowroomController?
    var allowsOrbitGestures: Bool = true
    var idleOrbit: Bool = false
    /// Quand `true`, cette scène n'est pas au premier plan (par exemple le
    /// menu principal pendant que le Garage est ouvert au-dessus) : son
    /// rendu continu et son orbite automatique sont suspendus pour ne pas
    /// consommer de GPU/CPU inutilement pendant qu'une autre section lourde
    /// est active. La scène et ses nœuds restent en mémoire et reprennent
    /// exactement où ils en étaient dès que `suspendRendering` repasse à
    /// `false`.
    var suspendRendering: Bool = false
    let onLoadErrors: ([String]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.032, green: 0.036, blue: 0.046, alpha: 1.0)
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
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
        context.coordinator.showroomController = showroomController

        // Construction de la scène hors du thread principal : aucune des
        // opérations de `GarageSceneBuilder` ne touche une scène déjà
        // attachée à un `SCNView` en cours de rendu, elle ne fait que
        // construire un graphe de nœuds détaché. Seule l'assignation finale
        // à la vue se fait sur le thread principal.
        let requestedVehicles = parkedVehicles
        let coordinator = context.coordinator
        DispatchQueue.global(qos: .userInitiated).async { [weak coordinator, weak view] in
            let built = GarageSceneBuilder.buildScene(parkedVehicles: requestedVehicles)

            DispatchQueue.main.async {
                // La vue ou son coordinateur ont pu disparaître (section
                // fermée) pendant que la construction tournait en arrière-
                // plan : on ne doit alors plus rien modifier.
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
            // La scène n'est pas encore construite : on mémorise les
            // dernières valeurs demandées pour les appliquer dès que
            // `apply(built:to:onLoadErrors:)` aura terminé.
            context.coordinator.pendingIdleOrbit = idleOrbit
            context.coordinator.pendingCameraTarget = cameraTarget
            context.coordinator.pendingSelectedVehicleID = selectedVehicleID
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

        if suspendRendering {
            // Section non visible : l'orbite automatique n'a aucune raison
            // de continuer à tourner pendant qu'elle n'est pas affichée.
            context.coordinator.cameraController?.stopIdleOrbit()
        } else if idleOrbit {
            context.coordinator.cameraController?.startIdleOrbit(speedRadPerSec: 0.14)
        } else {
            context.coordinator.cameraController?.stopIdleOrbit()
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
        var lastTarget: GarageCameraTarget?
        var lastVehicleID: String?
        var showroomController: VehicleShowroomController?

        /// `true` une fois que la scène construite en arrière-plan a été
        /// appliquée à la vue. Avant cela, `updateUIView` ne fait que
        /// mémoriser les dernières valeurs souhaitées.
        private(set) var isSceneReady = false
        /// `true` dès que la vue SwiftUI a été démontée : protège contre
        /// un chargement qui se terminerait après la fermeture de la
        /// section (le résultat est alors simplement ignoré).
        var isDismantled = false

        var pendingIdleOrbit = false
        var pendingCameraTarget: GarageCameraTarget?
        var pendingSelectedVehicleID: String?
        /// Conserve la première voiture garée demandée au moment de la
        /// construction, pour le calcul de la cible caméra de secours.
        var pendingParkedVehicleForFallback: GarageParkedVehicle?

        private var lastPanTranslation: CGPoint = .zero

        func apply(
            built: (scene: SCNScene, carNodes: [String: SCNNode], errors: [String]),
            to view: SCNView,
            onLoadErrors: ([String]) -> Void
        ) {
            view.scene = built.scene
            carNodes = built.carNodes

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
            }

            if let activeID = pendingSelectedVehicleID ?? pendingCameraTarget?.vehicleID,
               let node = built.carNodes[activeID],
               let spec = VehicleCatalog.spec(for: activeID) {
                showroomController?.bind(carNode: node, spec: spec)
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
