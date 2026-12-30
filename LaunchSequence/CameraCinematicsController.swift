import SceneKit

/// Drives the camera through the intro sequence: an opening wide shot
/// of the whole line-up, a three-quarter approach and close-up for
/// each of the three signature cars (in order), then a closing wide
/// shot before the logo appears.
///
/// Every position comes from `CameraShotPlanner`, which measures each
/// car's real bounding box — so the sequence automatically adapts to
/// each model's actual size and never clips into the bodywork, and
/// swapping in real USDZ models later needs no change here at all.
enum CameraCinematicsController {
    static func run(aroundCars cars: [SCNNode], cameraNode: SCNNode, totalDuration: Double) {
        guard !cars.isEmpty else { return }

        let combined = CameraShotPlanner.combinedBounds(of: cars)

        var weightedShots: [(shot: CameraShotPlanner.Shot, weight: Double)] = []

        // Opening wide shot: the whole line-up.
        weightedShots.append((
            CameraShotPlanner.Shot(
                position: SCNVector3(
                    combined.center.x - combined.horizontalRadius * 0.3,
                    combined.center.y + combined.height * 1.1,
                    combined.center.z + combined.horizontalRadius * 2.1
                ),
                lookAt: combined.center
            ),
            1.3
        ))

        // Two hero shots per car, in the fixed display order.
        for car in cars {
            let hero = CameraShotPlanner.twoHeroShots(around: car)
            weightedShots.append((hero.threeQuarter, 1.0))
            weightedShots.append((hero.closeUp, 0.8))
        }

        // Closing wide shot before the logo reveal.
        weightedShots.append((
            CameraShotPlanner.Shot(
                position: SCNVector3(
                    combined.center.x + combined.horizontalRadius * 0.4,
                    combined.center.y + combined.height * 1.6,
                    combined.center.z - combined.horizontalRadius * 2.3
                ),
                lookAt: combined.center
            ),
            1.2
        ))

        let totalWeight = weightedShots.reduce(0.0) { $0 + $1.weight }
        let actions: [SCNAction] = weightedShots.map { entry in
            let duration = totalDuration * (entry.weight / totalWeight)
            let move = SCNAction.move(to: entry.shot.position, duration: duration)
            move.timingMode = .easeInEaseOut
            let look = lookAtAction(target: entry.shot.lookAt, duration: duration)
            return SCNAction.group([move, look])
        }

        cameraNode.runAction(SCNAction.sequence(actions))
    }

    private static func lookAtAction(target: SCNVector3, duration: TimeInterval) -> SCNAction {
        SCNAction.customAction(duration: duration) { node, _ in
            node.look(at: target)
        }
    }
}
