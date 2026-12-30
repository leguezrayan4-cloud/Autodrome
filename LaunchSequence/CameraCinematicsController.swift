import SceneKit

enum CameraCinematicsController {
    enum CinematicError: LocalizedError {
        case invalidDuration
        case missingCamera

        var errorDescription: String? {
            switch self {
            case .invalidDuration:
                return "La durée de la cinématique doit être strictement positive."
            case .missingCamera:
                return "Impossible de lancer la cinématique sans caméra SceneKit."
            }
        }
    }

    static func run(aroundCars cars: [SCNNode], cameraNode: SCNNode, totalDuration: Double) throws {
        guard totalDuration.isFinite, totalDuration > 0 else {
            throw CinematicError.invalidDuration
        }
        guard let camera = cameraNode.camera else {
            throw CinematicError.missingCamera
        }

        let combined = try CameraShotPlanner.combinedBounds(of: cars)
        let wideHeight = combined.center.y + max(combined.height * 1.35, 1.8)
        let heroHeight = combined.center.y + max(combined.height * 0.8, 0.9)
        let closeHeight = combined.center.y + max(combined.height * 0.62, 0.75)
        let startAngle: Float = 0.25
        var waypoints = [
            CameraShotPlanner.Shot(
                position: cameraNode.position,
                lookAt: combined.center,
                fieldOfView: Float(camera.fieldOfView)
            ),
            CameraShotPlanner.orbitShot(
                around: combined,
                focusingOn: combined,
                angle: startAngle,
                cameraHeight: wideHeight,
                fieldOfView: 36
            )
        ]
        var previousAngle = startAngle

        for car in cars {
            let focus = try CameraShotPlanner.worldBounds(of: car)
            let focusAngle = CameraShotPlanner.nextOrbitAngle(
                focusingOn: focus,
                around: combined,
                after: previousAngle
            )
            let approachAngle = previousAngle + (focusAngle - previousAngle) * 0.7
            waypoints.append(
                CameraShotPlanner.orbitShot(
                    around: combined,
                    focusingOn: focus,
                    angle: approachAngle,
                    cameraHeight: heroHeight,
                    fieldOfView: 26
                )
            )
            waypoints.append(
                CameraShotPlanner.orbitShot(
                    around: combined,
                    focusingOn: focus,
                    angle: focusAngle,
                    cameraHeight: closeHeight,
                    fieldOfView: 18
                )
            )
            previousAngle = focusAngle
        }

        waypoints.append(
            CameraShotPlanner.orbitShot(
                around: combined,
                focusingOn: combined,
                angle: previousAngle + 0.45,
                cameraHeight: wideHeight,
                fieldOfView: 36
            )
        )

        let positions = waypoints.map(\.position)
        let targets = waypoints.map(\.lookAt)
        let fieldsOfView = waypoints.map(\.fieldOfView)
        let path = SCNAction.customAction(duration: totalDuration) { node, elapsedTime in
            let progress = min(max(Double(elapsedTime) / totalDuration, 0), 1)
            node.position = sample(positions, progress: progress)
            node.look(at: sample(targets, progress: progress))
            camera.fieldOfView = CGFloat(sample(fieldsOfView, progress: progress))
        }
        cameraNode.runAction(path, forKey: "cinematicCameraPath")

        for car in cars {
            let startingYaw = car.eulerAngles.y
            let turn = SCNAction.customAction(duration: totalDuration) { node, elapsedTime in
                let progress = min(max(Double(elapsedTime) / totalDuration, 0), 1)
                var angles = node.eulerAngles
                angles.y = startingYaw + Float((1 - cos(2 * .pi * progress)) * 0.0175)
                node.eulerAngles = angles
            }
            car.runAction(turn, forKey: "cinematicShowcaseTurn")
        }
    }

    private static func sample(_ points: [SCNVector3], progress: Double) -> SCNVector3 {
        guard points.count > 1 else { return points.first ?? SCNVector3Zero }

        let segmentCount = points.count - 1
        let scaledProgress = progress * Double(segmentCount)
        let segment = min(Int(scaledProgress), segmentCount - 1)
        let t = Float(scaledProgress - Double(segment))
        let p1 = points[segment]
        let p2 = points[segment + 1]
        let velocity1 = velocity(at: segment, points: points)
        let velocity2 = velocity(at: segment + 1, points: points)
        let acceleration1 = acceleration(at: segment, points: points)
        let acceleration2 = acceleration(at: segment + 1, points: points)

        return quintic(
            from: p1,
            to: p2,
            startVelocity: velocity1,
            endVelocity: velocity2,
            startAcceleration: acceleration1,
            endAcceleration: acceleration2,
            t: t
        )
    }

    private static func sample(_ points: [Float], progress: Double) -> Float {
        guard points.count > 1 else { return points.first ?? 0 }

        let segmentCount = points.count - 1
        let scaledProgress = progress * Double(segmentCount)
        let segment = min(Int(scaledProgress), segmentCount - 1)
        let t = Float(scaledProgress - Double(segment))
        let startVelocity = segment > 0 && segment < segmentCount
            ? (points[segment + 1] - points[segment - 1]) * 0.5
            : 0
        let endIndex = segment + 1
        let endVelocity = endIndex > 0 && endIndex < segmentCount
            ? (points[endIndex + 1] - points[endIndex - 1]) * 0.5
            : 0
        let startAcceleration = segment > 0 && segment < segmentCount
            ? points[segment + 1] + points[segment - 1] - 2 * points[segment]
            : 0
        let endAcceleration = endIndex > 0 && endIndex < segmentCount
            ? points[endIndex + 1] + points[endIndex - 1] - 2 * points[endIndex]
            : 0

        return quintic(
            start: points[segment],
            end: points[endIndex],
            startVelocity: startVelocity,
            endVelocity: endVelocity,
            startAcceleration: startAcceleration,
            endAcceleration: endAcceleration,
            t: t
        )
    }

    private static func velocity(at index: Int, points: [SCNVector3]) -> SCNVector3 {
        guard index > 0, index < points.count - 1 else { return SCNVector3Zero }
        return scaled(subtract(points[index + 1], points[index - 1]), by: 0.5)
    }

    private static func acceleration(at index: Int, points: [SCNVector3]) -> SCNVector3 {
        guard index > 0, index < points.count - 1 else { return SCNVector3Zero }
        let neighbors = add(points[index + 1], points[index - 1])
        return subtract(neighbors, scaled(points[index], by: 2))
    }

    private static func quintic(
        from start: SCNVector3,
        to end: SCNVector3,
        startVelocity: SCNVector3,
        endVelocity: SCNVector3,
        startAcceleration: SCNVector3,
        endAcceleration: SCNVector3,
        t: Float
    ) -> SCNVector3 {
        SCNVector3(
            quintic(
                start: start.x,
                end: end.x,
                startVelocity: startVelocity.x,
                endVelocity: endVelocity.x,
                startAcceleration: startAcceleration.x,
                endAcceleration: endAcceleration.x,
                t: t
            ),
            quintic(
                start: start.y,
                end: end.y,
                startVelocity: startVelocity.y,
                endVelocity: endVelocity.y,
                startAcceleration: startAcceleration.y,
                endAcceleration: endAcceleration.y,
                t: t
            ),
            quintic(
                start: start.z,
                end: end.z,
                startVelocity: startVelocity.z,
                endVelocity: endVelocity.z,
                startAcceleration: startAcceleration.z,
                endAcceleration: endAcceleration.z,
                t: t
            )
        )
    }

    private static func quintic(
        start: Float,
        end: Float,
        startVelocity: Float,
        endVelocity: Float,
        startAcceleration: Float,
        endAcceleration: Float,
        t: Float
    ) -> Float {
        let t2 = t * t
        let t3 = t2 * t
        let displacement = end - start - startVelocity - startAcceleration / 2
        let velocityDelta = endVelocity - startVelocity - startAcceleration
        let accelerationDelta = endAcceleration - startAcceleration
        let c3 = 10 * displacement - 4 * velocityDelta + 0.5 * accelerationDelta
        let c4 = -15 * displacement + 7 * velocityDelta - accelerationDelta
        let c5 = 6 * displacement - 3 * velocityDelta + 0.5 * accelerationDelta

        return start
            + startVelocity * t
            + startAcceleration / 2 * t2
            + c3 * t3
            + c4 * t3 * t
            + c5 * t3 * t2
    }

    private static func subtract(_ lhs: SCNVector3, _ rhs: SCNVector3) -> SCNVector3 {
        SCNVector3(lhs.x - rhs.x, lhs.y - rhs.y, lhs.z - rhs.z)
    }

    private static func add(_ lhs: SCNVector3, _ rhs: SCNVector3) -> SCNVector3 {
        SCNVector3(lhs.x + rhs.x, lhs.y + rhs.y, lhs.z + rhs.z)
    }

    private static func scaled(_ vector: SCNVector3, by factor: Float) -> SCNVector3 {
        SCNVector3(vector.x * factor, vector.y * factor, vector.z * factor)
    }
}
