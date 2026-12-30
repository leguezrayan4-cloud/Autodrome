import SceneKit
import UIKit

/// Assembles the cinematic showroom around the bundled licensed car models.
enum CinematicSceneBuilder {
    static let cameraNodeName = "cinematicCamera"

    static func buildScene() throws -> (scene: SCNScene, cars: [SCNNode]) {
        let scene = SCNScene()
        scene.background.contents = UIColor.black

        addFloor(to: scene)
        addLighting(to: scene)
        let cars = try addCars(to: scene)
        addCamera(to: scene)

        return (scene, cars)
    }

    private static func addFloor(to scene: SCNScene) {
        let floor = SCNFloor()
        floor.reflectivity = 0.22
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
        key.intensity = 1050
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
        rim.intensity = 350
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

    /// Fixed positions keep the three real models from overlapping.
    private static let layout: [(position: SCNVector3, yaw: Float)] = [
        (SCNVector3(x: 3.1, y: 0, z: 0.4), -.pi / 14),
        (SCNVector3(x: 0, y: 0, z: -0.8), .pi / 10),
        (SCNVector3(x: -3.1, y: 0, z: 0.2), 0)
    ]

    @discardableResult
    private static func addCars(to scene: SCNScene) throws -> [SCNNode] {
        var carNodes: [SCNNode] = []
        for (definition, placement) in zip(CarDefinition.signatureThree, layout) {
            let car = try CarFactory.makeCar(for: definition)
            CinematicHeadlightController.install(
                on: car,
                at: definition.headlightPositions
            )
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
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = -0.35
        camera.bloomIntensity = 0.18
        camera.bloomThreshold = 1.1

        let node = SCNNode()
        node.name = cameraNodeName
        node.camera = camera
        node.position = SCNVector3(x: 0, y: 1.6, z: 9)
        node.look(at: SCNVector3(0, 0.6, 0))
        scene.rootNode.addChildNode(node)
    }
}
