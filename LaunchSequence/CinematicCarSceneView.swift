import SwiftUI
import SceneKit
import UIKit

/// Bridges the SceneKit cinematic scene into SwiftUI. The scene
/// animates itself via SCNActions once attached, so this view stays
/// purely declarative — no per-frame driving code needed.
struct CinematicCarSceneView: UIViewRepresentable {
    let duration: Double

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .black
        view.antialiasingMode = .multisampling4X

        let built = CinematicSceneBuilder.buildScene()
        view.scene = built.scene
        view.pointOfView = built.scene.rootNode.childNode(
            withName: CinematicSceneBuilder.cameraNodeName,
            recursively: true
        )
        view.isPlaying = true

        if let cameraNode = view.pointOfView {
            CameraCinematicsController.run(
                aroundCars: built.cars,
                cameraNode: cameraNode,
                totalDuration: duration
            )
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        // Intentionally empty: the intro is a fixed, self-playing
        // sequence with no external state to push in.
    }
}
