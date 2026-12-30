import SceneKit
import UIKit

/// Builds provisional, clean-geometry stand-in cars using only
/// SceneKit primitives — no external assets required.
///
/// Each car is a single `SCNNode` named "provisionalCar", so later on
/// it can be swapped for a loaded USDZ model (see
/// Resources/Models_USDZ_TODO) just by changing what
/// `CinematicSceneBuilder.addCars` attaches, without touching the
/// camera, lighting, or timing code at all.
enum CarFactory {
    enum Style {
        case coupe, roadster, gt
    }

    static func makeCar(style: Style) -> SCNNode {
        let car = SCNNode()
        car.name = "provisionalCar"

        let bodyGeo = bodyGeometry(for: style)
        bodyGeo.materials = [paintMaterial(for: style)]
        let bodyNode = SCNNode(geometry: bodyGeo)
        bodyNode.position.y = 0.42
        car.addChildNode(bodyNode)

        let cabinGeo = SCNBox(
            width: bodyWidth(for: style) * 0.55,
            height: 0.38,
            length: bodyLength(for: style) * 0.42,
            chamferRadius: 0.08
        )
        cabinGeo.materials = [glassMaterial()]
        let cabinNode = SCNNode(geometry: cabinGeo)
        cabinNode.position = SCNVector3(0, 0.75, -0.1)
        car.addChildNode(cabinNode)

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

        return car
    }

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

        let node = SCNNode(geometry: tire)
        node.eulerAngles.z = Float.pi / 2
        return node
    }
}
