import SwiftUI
import SceneKit
import UIKit

/// Bridges the SceneKit cinematic scene into SwiftUI. The scene
/// animates itself via SCNActions once attached, so this view stays
/// purely declarative — no per-frame driving code needed for Step 1.
struct CinematicCarSceneView: UIViewRepresentable {
    let duration: Double

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .black
        view.antialiasingMode = .multisampling4X

        let scene = CinematicSceneBuilder.buildScene()
        view.scene = scene
        view.pointOfView = scene.rootNode.childNode(
            withName: CinematicSceneBuilder.cameraNodeName,
            recursively: true
        )
        view.isPlaying = true

        if let cameraNode = view.pointOfView {
            CameraCinematicsController.run(on: cameraNode, totalDuration: duration)
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        // Intentionally empty for Step 1: the intro is a fixed,
        // self-playing sequence with no external state to push in.
    }
}
