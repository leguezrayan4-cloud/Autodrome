import SwiftUI
import SceneKit
import UIKit

/// Bridges the SceneKit cinematic scene into SwiftUI. The scene
/// animates itself via SCNActions once attached, so this view stays
/// purely declarative — no per-frame driving code needed.
struct CinematicCarSceneView: UIViewRepresentable {
    let duration: Double
    let onError: (String) -> Void

    private enum PresentationError: LocalizedError {
        case missingCamera

        var errorDescription: String? {
            "La caméra de la cinématique est absente de la scène."
        }
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .black
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true

        do {
            let built = try CinematicSceneBuilder.buildScene()
            guard let cameraNode = built.scene.rootNode.childNode(
                withName: CinematicSceneBuilder.cameraNodeName,
                recursively: true
            ) else {
                throw PresentationError.missingCamera
            }

            view.scene = built.scene
            view.pointOfView = cameraNode
            view.audioListener = cameraNode
            try CameraCinematicsController.run(
                aroundCars: built.cars,
                cameraNode: cameraNode,
                totalDuration: duration
            )
            CinematicHeadlightController.animate(on: built.cars, duration: duration)
            do {
                try CinematicAudioController.run(
                    scene: built.scene,
                    cars: built.cars,
                    cameraNode: cameraNode
                )
            } catch {
                let onError = onError
                DispatchQueue.main.async {
                    onError(error.localizedDescription)
                }
            }
        } catch {
            view.scene = SCNScene()
            let onError = onError
            DispatchQueue.main.async {
                onError(error.localizedDescription)
            }
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        // Intentionally empty: the intro is a fixed, self-playing
        // sequence with no external state to push in.
    }

    /// Arrête explicitement le rendu dès que la cinématique est retirée de
    /// la hiérarchie SwiftUI (passage au menu principal), plutôt que de
    /// compter uniquement sur la désallocation de la vue.
    static func dismantleUIView(_ uiView: SCNView, coordinator: ()) {
        uiView.isPlaying = false
        uiView.scene = nil
    }
}
