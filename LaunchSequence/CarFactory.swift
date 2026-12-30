import SceneKit
import UIKit

/// Builds AUTODROME's three signature cars using only SceneKit
/// primitives — detailed, original designs, not simple placeholder
/// boxes. See `CarDefinition` for the important note on licensing
/// and real vs. procedural models.
///
/// Each car is a single `SCNNode` named after its `CarDefinition.id`
/// (e.g. "vantis-gt"), with all its visual detail as child nodes. That
/// means `CameraShotPlanner` can measure the whole car's bounding box
/// automatically — swapping a procedural car for a loaded USDZ model
/// later needs no change to the camera or menu code, only to
/// `makeCar(for:)` itself.
enum CarFactory {
    enum Style {
        case coupe, roadster, gt
    }

    static func makeCar(for definition: CarDefinition) -> SCNNode {
        let car = makeCar(style: definition.style)
        car.name = definition.id
        return car
    }

    static func makeCar(style: Style) -> SCNNode {
        let car = SCNNode()

        let bodyGeo = bodyGeometry(for: style)
        bodyGeo.materials = [paintMaterial(for: style)]
        let bodyNode = SCNNode(geometry: bodyGeo)
        bodyNode.position.y = 0.42
        car.addChildNode(bodyNode)

        car.addChildNode(makeCabin(for: style))
        car.addChildNode(makeGrille(for: style))
        addHeadlights(to: car, style: style)
        addMirrors(to: car, style: style)
        addWheels(to: car, style: style)

        if style == .gt {
            car.addChildNode(makeSpoiler(for: style))
        }

        return car
    }

    // MARK: - Body components

    private static func makeCabin(for style: Style) -> SCNNode {
        let cabinGeo = SCNBox(
            width: bodyWidth(for: style) * 0.55,
            height: 0.38,
            length: bodyLength(for: style) * 0.42,
            chamferRadius: 0.1
        )
        cabinGeo.materials = [glassMaterial()]
        let node = SCNNode(geometry: cabinGeo)
        node.position = SCNVector3(0, 0.75, -0.1)
        return node
    }

    private static func makeGrille(for style: Style) -> SCNNode {
        let grille = SCNBox(
            width: bodyWidth(for: style) * 0.7,
            height: 0.16,
            length: 0.06,
            chamferRadius: 0.02
        )
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.02, alpha: 1.0)
        material.metalness.contents = 0.6
        material.roughness.contents = 0.4
        material.lightingModel = .physicallyBased
        grille.materials = [material]

        let node = SCNNode(geometry: grille)
        node.position = SCNVector3(0, 0.38, Float(bodyLength(for: style) / 2) + 0.02)
        return node
    }

    private static func addHeadlights(to car: SCNNode, style: Style) {
        let lightGeo = SCNBox(width: 0.26, height: 0.1, length: 0.04, chamferRadius: 0.02)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.95, alpha: 1.0)
        material.emission.contents = UIColor(white: 0.9, alpha: 1.0)
        material.lightingModel = .physicallyBased
        lightGeo.materials = [material]

        let halfWidth = Float(bodyWidth(for: style) / 2) - 0.22
        let frontZ = Float(bodyLength(for: style) / 2) + 0.01

        for xSign: Float in [-1, 1] {
            let node = SCNNode(geometry: lightGeo)
            node.position = SCNVector3(halfWidth * xSign, 0.42, frontZ)
            car.addChildNode(node)
        }
    }

    private static func addMirrors(to car: SCNNode, style: Style) {
        let mirrorGeo = SCNBox(width: 0.08, height: 0.1, length: 0.16, chamferRadius: 0.02)
        mirrorGeo.materials = [paintMaterial(for: style)]

        let halfWidth = Float(bodyWidth(for: style) / 2) + 0.05

        for xSign: Float in [-1, 1] {
            let node = SCNNode(geometry: mirrorGeo)
            node.position = SCNVector3(halfWidth * xSign, 0.78, 0.55)
            car.addChildNode(node)
        }
    }

    private static func makeSpoiler(for style: Style) -> SCNNode {
        let wing = SCNBox(
            width: bodyWidth(for: style) * 0.85,
            height: 0.05,
            length: 0.3,
            chamferRadius: 0.02
        )
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 0.03, alpha: 1.0)
        material.metalness.contents = 0.4
        material.roughness.contents = 0.5
        material.lightingModel = .physicallyBased
        wing.materials = [material]

        let node = SCNNode(geometry: wing)
        node.position = SCNVector3(0, 0.78, -Float(bodyLength(for: style) / 2) + 0.1)
        return node
    }

    private static func addWheels(to car: SCNNode, style: Style) {
        let wheelOffsetX = Float(bodyWidth(for: style) / 2 - 0.05)
        let wheelOffsetZ = Float(bodyLength(for: style) / 2 - 0.35)
        for xSign: Float in [-1, 1] {
            for zSign: Float in [-1, 1] {
                let wheel = makeWheel()
                wheel.position = SCNVector3(
                    x: wheelOffsetX * xSign,
                    y: 0.18,
                    z: wheelOffsetZ * zSign
                )
                car.addChildNode(wheel)
            }
        }
    }

    // MARK: - Dimensions (used by CameraShotPlanner's fallback math,
    // and by the geometry above). The real source of truth for shot
    // planning is the node's measured `boundingBox`, not these
    // numbers — see CameraShotPlanner.

    private static func bodyGeometry(for style: Style) -> SCNBox {
        SCNBox(
            width: bodyWidth(for: style),
            height: 0.5,
            length: bodyLength(for: style),
            chamferRadius: 0.18
        )
    }

    private static func bodyWidth(for style: Style) -> CGFloat {
        switch style {
        case .coupe: return 1.75
        case .roadster: return 1.7
        case .gt: return 1.9
        }
    }

    private static func bodyLength(for style: Style) -> CGFloat {
        switch style {
        case .coupe: return 4.2
        case .roadster: return 3.9
        case .gt: return 4.6
        }
    }

    // MARK: - Materials

    private static func paintMaterial(for style: Style) -> SCNMaterial {
        let material = SCNMaterial()
        switch style {
        case .coupe:
            material.diffuse.contents = UIColor(red: 0.75, green: 0.05, blue: 0.08, alpha: 1.0)
        case .roadster:
            material.diffuse.contents = UIColor(white: 0.85, alpha: 1.0)
        case .gt:
            material.diffuse.contents = UIColor(red: 0.08, green: 0.12, blue: 0.22, alpha: 1.0)
        }
        material.metalness.contents = 0.85
        material.roughness.contents = 0.22
        material.lightingModel = .physicallyBased
        return material
    }

    private static func glassMaterial() -> SCNMaterial {
        let glass = SCNMaterial()
        glass.diffuse.contents = UIColor(white: 0.05, alpha: 1.0)
        glass.metalness.contents = 0.9
        glass.roughness.contents = 0.05
        glass.lightingModel = .physicallyBased
        return glass
    }

    private static func makeWheel() -> SCNNode {
        let tire = SCNCylinder(radius: 0.34, height: 0.24)
        let tireMaterial = SCNMaterial()
        tireMaterial.diffuse.contents = UIColor(white: 0.03, alpha: 1.0)
        tireMaterial.roughness.contents = 0.9
        tireMaterial.lightingModel = .physicallyBased
        tire.materials = [tireMaterial]

        let hub = SCNCylinder(radius: 0.14, height: 0.26)
        let hubMaterial = SCNMaterial()
        hubMaterial.diffuse.contents = UIColor(white: 0.75, alpha: 1.0)
        hubMaterial.metalness.contents = 1.0
        hubMaterial.roughness.contents = 0.25
        hubMaterial.lightingModel = .physicallyBased
        hub.materials = [hubMaterial]

        let node = SCNNode(geometry: tire)
        node.eulerAngles.z = Float.pi / 2
        let hubNode = SCNNode(geometry: hub)
        node.addChildNode(hubNode)
        return node
    }
}
