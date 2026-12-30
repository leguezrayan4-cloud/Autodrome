import SceneKit

enum CameraShotPlanner {
    enum PlanningError: LocalizedError {
        case missingGeometry(String)
        case emptyLineup

        var errorDescription: String? {
            switch self {
            case .missingGeometry(let name):
                return "Impossible de calculer le cadrage : la voiture « \(name) » n’a pas de géométrie."
            case .emptyLineup:
                return "Impossible de calculer le cadrage d’une scène sans voiture."
            }
        }
    }

    struct Shot {
        let position: SCNVector3
        let lookAt: SCNVector3
        let fieldOfView: Float
    }

    struct WorldBounds {
        let minimum: SCNVector3
        let maximum: SCNVector3

        var center: SCNVector3 {
            SCNVector3(
                (minimum.x + maximum.x) / 2,
                (minimum.y + maximum.y) / 2,
                (minimum.z + maximum.z) / 2
            )
        }

        var horizontalRadius: Float {
            let halfWidth = (maximum.x - minimum.x) / 2
            let halfDepth = (maximum.z - minimum.z) / 2
            return (halfWidth * halfWidth + halfDepth * halfDepth).squareRoot()
        }

        var height: Float { maximum.y - minimum.y }
    }

    private static let clearance: Float = 0.75
    private static let orbitClearance: Float = 2.5

    static func worldBounds(of node: SCNNode) throws -> WorldBounds {
        guard let (minimum, maximum) = worldGeometryBounds(of: node) else {
            throw PlanningError.missingGeometry(node.name ?? "inconnue")
        }

        return WorldBounds(minimum: minimum, maximum: maximum)
    }

    static func orbitShot(
        around lineup: WorldBounds,
        focusingOn focus: WorldBounds,
        angle: Float,
        cameraHeight: Float,
        fieldOfView: Float
    ) -> Shot {
        let radius = lineup.horizontalRadius + orbitClearance
        return Shot(
            position: SCNVector3(
                lineup.center.x + sin(angle) * radius,
                cameraHeight,
                lineup.center.z + cos(angle) * radius
            ),
            lookAt: focus.center,
            fieldOfView: fieldOfView
        )
    }

    static func nextOrbitAngle(
        focusingOn focus: WorldBounds,
        around lineup: WorldBounds,
        after previousAngle: Float
    ) -> Float {
        let dx = focus.center.x - lineup.center.x
        let dz = focus.center.z - lineup.center.z
        var angle: Float
        if (dx * dx + dz * dz).squareRoot() < 0.2 {
            angle = previousAngle + .pi / 2
        } else {
            angle = Float(atan2(Double(dx), Double(dz)))
        }

        while angle <= previousAngle {
            angle += 2 * .pi
        }
        return angle
    }

    static func combinedBounds(of nodes: [SCNNode]) throws -> WorldBounds {
        let bounds = try nodes.map(worldBounds(of:))
        guard let first = bounds.first else {
            throw PlanningError.emptyLineup
        }

        var minimumX = first.minimum.x
        var maximumX = first.maximum.x
        var minimumY = first.minimum.y
        var maximumY = first.maximum.y
        var minimumZ = first.minimum.z
        var maximumZ = first.maximum.z

        for bound in bounds.dropFirst() {
            minimumX = min(minimumX, bound.minimum.x)
            maximumX = max(maximumX, bound.maximum.x)
            minimumY = min(minimumY, bound.minimum.y)
            maximumY = max(maximumY, bound.maximum.y)
            minimumZ = min(minimumZ, bound.minimum.z)
            maximumZ = max(maximumZ, bound.maximum.z)
        }

        return WorldBounds(
            minimum: SCNVector3(minimumX, minimumY, minimumZ),
            maximum: SCNVector3(maximumX, maximumY, maximumZ)
        )
    }

    private static func worldGeometryBounds(of root: SCNNode) -> (SCNVector3, SCNVector3)? {
        let greatest = Float.greatestFiniteMagnitude
        var minimum = SCNVector3(greatest, greatest, greatest)
        var maximum = SCNVector3(-greatest, -greatest, -greatest)
        var foundGeometry = false

        func includeGeometry(on node: SCNNode) {
            guard let geometry = node.geometry else { return }
            let (geometryMinimum, geometryMaximum) = geometry.boundingBox
            let corners = [
                SCNVector3(geometryMinimum.x, geometryMinimum.y, geometryMinimum.z),
                SCNVector3(geometryMinimum.x, geometryMinimum.y, geometryMaximum.z),
                SCNVector3(geometryMinimum.x, geometryMaximum.y, geometryMinimum.z),
                SCNVector3(geometryMinimum.x, geometryMaximum.y, geometryMaximum.z),
                SCNVector3(geometryMaximum.x, geometryMinimum.y, geometryMinimum.z),
                SCNVector3(geometryMaximum.x, geometryMinimum.y, geometryMaximum.z),
                SCNVector3(geometryMaximum.x, geometryMaximum.y, geometryMinimum.z),
                SCNVector3(geometryMaximum.x, geometryMaximum.y, geometryMaximum.z)
            ]

            for corner in corners {
                let point = node.convertPosition(corner, to: nil)
                minimum.x = min(minimum.x, point.x)
                minimum.y = min(minimum.y, point.y)
                minimum.z = min(minimum.z, point.z)
                maximum.x = max(maximum.x, point.x)
                maximum.y = max(maximum.y, point.y)
                maximum.z = max(maximum.z, point.z)
            }
            foundGeometry = true
        }

        includeGeometry(on: root)
        root.enumerateChildNodes { node, _ in
            includeGeometry(on: node)
        }

        guard foundGeometry else { return nil }
        return (minimum, maximum)
    }
}
