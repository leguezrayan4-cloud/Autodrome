import SceneKit
import UIKit

/// Assembles the whole cinematic scene: a reflective floor, dramatic
/// three-point lighting, a small row of provisional cars, and the
/// camera the sequence will fly around.
enum CinematicSceneBuilder {
    static let cameraNodeName = "cinematicCamera"

    /// Builds the scene and returns it together with the three
    /// signature car nodes (in fixed display order), so the caller
    /// can hand them to `CameraCinematicsController` without having
    /// to re-look them up by name.
    static func buildScene() -> (scene: SCNScene, cars: [SCNNode]) {
        let scene = SCNScene()
        scene.background.contents = UIColor.black

        addFloor(to: scene)
        addLighting(to: scene)
        let cars = addCars(to: scene)
        addCamera(to: scene)

        return (scene, cars)
    }

    private static func addFloor(to scene: SCNScene) {
        let floor = SCNFloor()
        floor.reflectivity = 0.35
        floor.reflectionFalloffEnd = 12

        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.03, alpha: 1.0)
        material.metalness.contents = 0.2
        material.roughness.contents = 0.6
        floor.firstMaterial = material

        scene.rootNode.addChildNode(SCNNode(geometry: floor))
    }

    private static func addLighting(to scene: SCNScene) {
        // Key light: warm spot, casts shadows, gives the "showroom" feel.
        let key = SCNLight()
        key.type = .spot
        key.intensity = 1400
        key.color = UIColor(red: 1.0, green: 0.85, blue: 0.7, alpha: 1.0)
        key.spotInnerAngle = 20
        key.spotOuterAngle = 55
        key.castsShadow = true
        key.shadowRadius = 8
        key.shadowColor = UIColor.black.withAlphaComponent(0.8)
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(x: -6, y: 9, z: 8)
        keyNode.look(at: SCNVector3(0, 0.5, 0))
        scene.rootNode.addChildNode(keyNode)

        // Rim light: cool directional, separates the cars from the background.
        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = 500
        rim.color = UIColor(red: 0.4, green: 0.6, blue: 1.0, alpha: 1.0)
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.eulerAngles = SCNVector3(x: -Float.pi / 4, y: Float.pi / 3, z: 0)
        scene.rootNode.addChildNode(rimNode)

        // Low ambient fill so shadows aren't pure black.
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 60
        ambient.color = UIColor.white
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }

    /// Fixed world position/rotation per signature car, matched by
    /// index to `CarDefinition.signatureThree`. The layout itself is
    /// hand-placed; each car's real measured size (not these numbers)
    /// is what the camera actually uses — see `CameraShotPlanner`.
    private static let layout: [(position: SCNVector3, yaw: Float)] = [
        (SCNVector3(x: 3.4, y: 0, z: 0.4), -.pi / 14),   // vantis-gt
        (SCNVector3(x: 0, y: 0, z: -1.2), .pi / 10),     // aurora-spyder
        (SCNVector3(x: -3.2, y: 0, z: 0), 0)              // brutus-450
    ]

    @discardableResult
    private static func addCars(to scene: SCNScene) -> [SCNNode] {
        var carNodes: [SCNNode] = []
        for (index, definition) in CarDefinition.signatureThree.enumerated() {
            let car = CarFactory.makeCar(for: definition)
            let placement = layout[index % layout.count]
            car.position = placement.position
            car.eulerAngles.y = placement.yaw
            scene.rootNode.addChildNode(car)
            carNodes.append(car)
        }
        return carNodes
    }

    private static func addCamera(to scene: SCNScene) {
        let camera = SCNCamera()
        camera.fieldOfView = 36
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = true
        camera.bloomIntensity = 0.6
        camera.bloomThreshold = 0.75

        let node = SCNNode()
        node.name = cameraNodeName
        node.camera = camera
        node.position = SCNVector3(x: 0, y: 1.6, z: 9)
        node.look(at: SCNVector3(0, 0.6, 0))
        scene.rootNode.addChildNode(node)
    }
}
