import Foundation
import SceneKit
import UIKit

enum DrivingWorldSceneBuilder {
    private static let trackRadius: Float = 72
    private static let trackWidth: Float = 15
    private static let trackSegments = 128

    static func buildScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(
            red: 0.48,
            green: 0.66,
            blue: 0.79,
            alpha: 1
        )
        scene.fogColor = UIColor(red: 0.56, green: 0.68, blue: 0.73, alpha: 1)
        scene.fogStartDistance = 250
        scene.fogEndDistance = 680
        scene.physicsWorld.gravity = SCNVector3(0, -9.8, 0)
        scene.physicsWorld.timeStep = 1.0 / 60.0

        addGround(to: scene)
        addRoad(to: scene)
        addLighting(to: scene)
        return scene
    }

    static func makeCamera(in scene: SCNScene) -> SCNNode {
        let camera = SCNCamera()
        camera.fieldOfView = 62
        camera.zNear = 0.1
        camera.zFar = 900
        let node = SCNNode()
        node.name = "drivingFollowCamera"
        node.camera = camera
        node.position = SCNVector3(0, 4, trackRadius - 10)
        node.look(at: SCNVector3(0, 1, trackRadius))
        scene.rootNode.addChildNode(node)
        return node
    }

    static func initialTransform(for definition: CarDefinition) -> SavedVehicleTransform {
        let startOffset = Float(
            CarDefinition.signatureThree.firstIndex(where: { $0.id == definition.id }) ?? 0
        ) * 5
        return SavedVehicleTransform(
            position: SCNVector3(startOffset, 0.52, trackRadius),
            yaw: -.pi / 2
        )
    }

    private static func addGround(to scene: SCNScene) {
        let ground = SCNBox(
            width: 1_200,
            height: 0.5,
            length: 1_200,
            chamferRadius: 0
        )
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.18, green: 0.28, blue: 0.18, alpha: 1)
        material.roughness.contents = 0.96
        material.metalness.contents = 0
        ground.firstMaterial = material

        let node = SCNNode(geometry: ground)
        node.position = SCNVector3(0, -0.28, 0)
        node.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        node.physicsBody?.friction = 1.1
        scene.rootNode.addChildNode(node)
    }

    private static func addRoad(to scene: SCNScene) {
        var vertices: [SCNVector3] = []
        var indices: [UInt32] = []
        let innerRadius = trackRadius - trackWidth / 2
        let outerRadius = trackRadius + trackWidth / 2

        for segment in 0..<trackSegments {
            let angle = Float(segment) / Float(trackSegments) * 2 * .pi
            let nextAngle = Float(segment + 1) / Float(trackSegments) * 2 * .pi
            vertices.append(SCNVector3(cos(angle) * innerRadius, -0.025, sin(angle) * innerRadius))
            vertices.append(SCNVector3(cos(angle) * outerRadius, -0.025, sin(angle) * outerRadius))
            vertices.append(SCNVector3(cos(nextAngle) * innerRadius, -0.025, sin(nextAngle) * innerRadius))
            vertices.append(SCNVector3(cos(nextAngle) * outerRadius, -0.025, sin(nextAngle) * outerRadius))

            let base = UInt32(segment * 4)
            indices.append(contentsOf: [
                base, base + 2, base + 1,
                base + 1, base + 2, base + 3
            ])
        }

        let vertexSource = SCNGeometrySource(vertices: vertices)
        let indexData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let element = SCNGeometryElement(
            data: indexData,
            primitiveType: .triangles,
            primitiveCount: indices.count / 3,
            bytesPerIndex: MemoryLayout<UInt32>.size
        )
        let road = SCNGeometry(sources: [vertexSource], elements: [element])
        let asphalt = SCNMaterial()
        asphalt.diffuse.contents = UIColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 1)
        asphalt.roughness.contents = 0.86
        asphalt.metalness.contents = 0.02
        road.materials = [asphalt]
        let roadNode = SCNNode(geometry: road)
        roadNode.name = "freeDriveAsphaltLoop"
        scene.rootNode.addChildNode(roadNode)

        addRoadMarkings(to: scene)
    }

    private static func addRoadMarkings(to scene: SCNScene) {
        let dashCount = 64
        let dash = SCNBox(width: 0.14, height: 0.025, length: 2.2, chamferRadius: 0.01)
        let paint = SCNMaterial()
        paint.diffuse.contents = UIColor(white: 0.84, alpha: 1)
        paint.roughness.contents = 0.75
        dash.firstMaterial = paint

        for index in stride(from: 0, to: dashCount, by: 2) {
            let angle = Float(index) / Float(dashCount) * 2 * .pi
            let node = SCNNode(geometry: dash)
            node.position = SCNVector3(
                cos(angle) * trackRadius,
                0.002,
                sin(angle) * trackRadius
            )
            node.eulerAngles.y = -angle
            scene.rootNode.addChildNode(node)
        }
    }

    private static func addLighting(to scene: SCNScene) {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 470
        ambient.color = UIColor(white: 0.82, alpha: 1)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 820
        sun.color = UIColor(red: 1, green: 0.91, blue: 0.77, alpha: 1)
        sun.castsShadow = true
        sun.shadowRadius = 9
        sun.shadowColor = UIColor.black.withAlphaComponent(0.35)
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-Float.pi / 3.5, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sunNode)
    }
}
