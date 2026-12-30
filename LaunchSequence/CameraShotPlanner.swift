import SceneKit

/// Computes camera shots from a car's *actual measured* world bounding
/// box (`SCNNode.boundingBox`, which SceneKit derives from the node's
/// own geometry plus all its children) rather than from hardcoded
/// numbers.
///
/// This is what makes the camera "adapt automatically": it works
/// identically whether `carNode` is built from primitives (today) or
/// later holds a loaded USDZ model — as long as the model's geometry
/// is attached somewhere under that node, its measured size is what
/// drives every shot, so the camera can't end up positioned inside
/// the bodywork, wheels, or glass.
enum CameraShotPlanner {
    struct Shot {
        let position: SCNVector3
        let lookAt: SCNVector3
    }

    /// Extra distance kept beyond the car's measured bounding radius,
    /// so even the closest shot stays just outside the silhouette.
    private static let clearance: Float = 0.55

    struct WorldBounds {
        let center: SCNVector3
        let horizontalRadius: Float
        let height: Float
    }

    /// Measures a node's true bounding box in world space, accounting
    /// for its position and rotation (cars are only ever rotated
    /// around Y in this scene).
    static func worldBounds(of node: SCNNode) -> WorldBounds {
        let (localMin, localMax) = node.boundingBox
        let localCorners: [SCNVector3] = [
            SCNVector3(localMin.x, localMin.y, localMin.z),
            SCNVector3(localMin.x, localMin.y, localMax.z),
            SCNVector3(localMin.x, localMax.y, localMin.z),
            SCNVector3(localMin.x, localMax.y, localMax.z),
            SCNVector3(localMax.x, localMin.y, localMin.z),
            SCNVector3(localMax.x, localMin.y, localMax.z),
            SCNVector3(localMax.x, localMax.y, localMin.z),
            SCNVector3(localMax.x, localMax.y, localMax.z)
        ]

        let worldCorners = localCorners.map { node.convertPosition($0, to: nil) }

        var minW = worldCorners[0]
        var maxW = worldCorners[0]
        for corner in worldCorners {
            minW.x = min(minW.x, corner.x)
            minW.y = min(minW.y, corner.y)
            minW.z = min(minW.z, corner.z)
            maxW.x = max(maxW.x, corner.x)
            maxW.y = max(maxW.y, corner.y)
            maxW.z = max(maxW.z, corner.z)
        }

        let center = SCNVector3((minW.x + maxW.x) / 2, (minW.y + maxW.y) / 2, (minW.z + maxW.z) / 2)
        let horizontalRadius = worldCorners.reduce(Float(0)) { farthest, corner in
            let dx = corner.x - center.x
            let dz = corner.z - center.z
            return max(farthest, (dx * dx + dz * dz).squareRoot())
        }

        return WorldBounds(center: center, horizontalRadius: horizontalRadius, height: maxW.y - minW.y)
    }

    /// Two hero shots for a single car: an approaching three-quarter
    /// front view, then a close-up on the bodywork. Both are derived
    /// purely from that car's own measured size.
    static func twoHeroShots(around carNode: SCNNode) -> (threeQuarter: Shot, closeUp: Shot) {
        let b = worldBounds(of: carNode)
        let r = b.horizontalRadius + clearance
        let c = b.center
        let eye = max(b.height * 0.55, 0.4)

        let threeQuarter = Shot(
            position: SCNVector3(c.x - r * 1.2, c.y + eye * 1.3, c.z + r * 1.7),
            lookAt: c
        )
        let closeUp = Shot(
            position: SCNVector3(c.x + r * 0.55, c.y + eye * 0.35, c.z + r * 0.6),
            lookAt: SCNVector3(c.x + r * 0.15, c.y + eye * 0.3, c.z + r * 0.1)
        )
        return (threeQuarter, closeUp)
    }

    /// A side-profile shot, kept separate since not every car needs
    /// one in a given sequence.
    static func sideProfileShot(around carNode: SCNNode) -> Shot {
        let b = worldBounds(of: carNode)
        let r = b.horizontalRadius + clearance
        let c = b.center
        let eye = max(b.height * 0.5, 0.35)
        return Shot(position: SCNVector3(c.x + r * 2.0, c.y + eye, c.z), lookAt: c)
    }

    /// A rear shot.
    static func rearShot(around carNode: SCNNode) -> Shot {
        let b = worldBounds(of: carNode)
        let r = b.horizontalRadius + clearance
        let c = b.center
        let eye = max(b.height * 0.6, 0.4)
        return Shot(position: SCNVector3(c.x + r * 0.8, c.y + eye * 1.2, c.z - r * 1.6), lookAt: c)
    }

    /// Bounds enclosing every car in `nodes`, used for the opening and
    /// closing wide establishing shots.
    static func combinedBounds(of nodes: [SCNNode]) -> WorldBounds {
        let allBounds = nodes.map(worldBounds(of:))
        guard let first = allBounds.first else {
            return WorldBounds(center: SCNVector3Zero, horizontalRadius: 4, height: 1)
        }

        var minX = first.center.x - first.horizontalRadius
        var maxX = first.center.x + first.horizontalRadius
        var minZ = first.center.z - first.horizontalRadius
        var maxZ = first.center.z + first.horizontalRadius
        var maxHeight = first.height

        for b in allBounds.dropFirst() {
            minX = min(minX, b.center.x - b.horizontalRadius)
            maxX = max(maxX, b.center.x + b.horizontalRadius)
            minZ = min(minZ, b.center.z - b.horizontalRadius)
            maxZ = max(maxZ, b.center.z + b.horizontalRadius)
            maxHeight = max(maxHeight, b.height)
        }

        let center = SCNVector3((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
        let radius = max(
            max(maxX - center.x, maxZ - center.z),
            max(center.x - minX, center.z - minZ)
        )
        return WorldBounds(center: center, horizontalRadius: radius, height: maxHeight)
    }
}
