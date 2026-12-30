import SceneKit
import SwiftUI
import UIKit

struct DrivingWorldSceneView: UIViewRepresentable {
    let definition: CarDefinition
    let controls: DrivingControls
    let onError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.48, green: 0.66, blue: 0.79, alpha: 1)
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true

        do {
            let runtime = try DrivingWorldRuntime(
                definition: definition,
                onSaveError: onError
            )
            context.coordinator.runtime = runtime
            view.scene = runtime.scene
            view.pointOfView = runtime.scene.rootNode.childNode(
                withName: "drivingFollowCamera",
                recursively: true
            )
            view.delegate = runtime
            view.isPlaying = true
        } catch {
            let onError = onError
            DispatchQueue.main.async {
                onError(error.localizedDescription)
            }
        }

        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.runtime?.setControls(controls)
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.runtime?.saveCurrentTransform()
        uiView.isPlaying = false
        uiView.delegate = nil
    }

    final class Coordinator {
        var runtime: DrivingWorldRuntime?
    }
}
