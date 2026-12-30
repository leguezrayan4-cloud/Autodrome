import Combine
import Foundation
import Metal
import SceneKit
import UIKit

/// Génère et met en cache des miniatures 3D réelles à partir des modèles USDZ
/// pour la barre de sélection horizontale du lobby.
final class VehicleThumbnailCache: ObservableObject {
    static let shared = VehicleThumbnailCache()

    @Published private(set) var thumbnails: [String: UIImage] = [:]
    private let renderQueue = DispatchQueue(label: "autodrome.thumbnails", qos: .userInitiated)
    private var inFlight = Set<String>()

    func loadThumbnailIfNeeded(for spec: VehicleSpec) {
        if thumbnails[spec.id] != nil || inFlight.contains(spec.id) {
            return
        }
        inFlight.insert(spec.id)

        renderQueue.async { [weak self] in
            let image = Self.renderThumbnail(for: spec)
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight.remove(spec.id)
                if let image {
                    self.thumbnails[spec.id] = image
                }
            }
        }
    }

    private static func renderThumbnail(for spec: VehicleSpec) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)

        guard let car = try? CarFactory.makeCar(for: spec.carDefinition) else { return nil }
        car.eulerAngles.y = .pi * 0.18
        scene.rootNode.addChildNode(car)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 280
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let key = SCNLight()
        key.type = .directional
        key.intensity = 1_100
        key.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1.0)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.eulerAngles = SCNVector3(-0.65, 0.75, 0)
        scene.rootNode.addChildNode(keyNode)

        let camera = SCNCamera()
        camera.fieldOfView = 35
        let camNode = SCNNode()
        camNode.camera = camera
        camNode.position = SCNVector3(3.1, 1.3, 4.6)
        camNode.look(at: SCNVector3(0, 0.55, 0))
        scene.rootNode.addChildNode(camNode)

        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camNode
        return renderer.snapshot(atTime: 0, with: CGSize(width: 320, height: 180), antialiasingMode: .multisampling4X)
    }
}
