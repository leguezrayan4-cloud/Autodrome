import SceneKit

/// Drives the camera through a fixed sequence of cinematic shots:
/// front three-quarter, side profile, a close-up on bodywork, a rear
/// shot, then a final establishing shot — all expressed as
/// `SCNAction`s so the scene animates itself once attached. No
/// per-frame game-loop code is needed for Step 1.
enum CameraCinematicsController {
    static func run(on cameraNode: SCNNode, totalDuration: Double) {
        let shots = buildShots(totalDuration: totalDuration)
        let actions = shots.map { shot -> SCNAction in
            let move = SCNAction.move(to: shot.position, duration: shot.duration)
            move.timingMode = .easeInEaseOut
            let look = lookAtAction(target: shot.lookAt, duration: shot.duration)
            return SCNAction.group([move, look])
        }

        cameraNode.runAction(SCNAction.sequence(actions))
    }

    private struct Shot {
        let position: SCNVector3
        let lookAt: SCNVector3
        let duration: TimeInterval
    }

    private static func buildShots(totalDuration: Double) -> [Shot] {
        // Five shots sharing the total intro duration:
        // 1. Front three-quarter   2. Side profile
        // 3. Close-up on bodywork  4. Rear shot
        // 5. Final wide shot
        let perShot = totalDuration / 5.0
        return [
            Shot(position: SCNVector3(0, 1.6, 9), lookAt: SCNVector3(0, 0.6, 0), duration: perShot),
            Shot(position: SCNVector3(-5, 1.1, 2), lookAt: SCNVector3(-3.2, 0.5, 0), duration: perShot),
            Shot(position: SCNVector3(0.3, 0.6, -2.4), lookAt: SCNVector3(0, 0.55, -1.2), duration: perShot),
            Shot(position: SCNVector3(5.6, 0.9, 3.5), lookAt: SCNVector3(3.4, 0.5, 0.4), duration: perShot),
            Shot(position: SCNVector3(2, 1.3, -6), lookAt: SCNVector3(0, 0.5, 0), duration: perShot)
        ]
    }

    private static func lookAtAction(target: SCNVector3, duration: TimeInterval) -> SCNAction {
        SCNAction.customAction(duration: duration) { node, _ in
            node.look(at: target)
        }
    }
}
