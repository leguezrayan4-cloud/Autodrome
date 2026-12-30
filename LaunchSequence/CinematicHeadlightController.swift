import SceneKit
import UIKit

enum CinematicHeadlightController {
    private static let lightNodePrefix = "cinematicHeadlight"

    static func install(on car: SCNNode, at positions: [SCNVector3]) {
        for (index, position) in positions.enumerated() {
            let light = SCNLight()
            light.type = .spot
            light.color = UIColor.white
            light.intensity = 0
            light.spotInnerAngle = 12
            light.spotOuterAngle = 30
            light.attenuationFalloffExponent = 2
            light.attenuationStartDistance = 0.25
            light.attenuationEndDistance = 8
            light.castsShadow = false

            let node = SCNNode()
            node.name = "\(lightNodePrefix)-\(index)"
            node.position = position
            node.eulerAngles = SCNVector3(x: -0.06, y: .pi, z: 0)
            node.light = light
            car.addChildNode(node)
        }
    }

    static func animate(on cars: [SCNNode], duration: Double) {
        for (carIndex, car) in cars.enumerated() {
            let startTime = duration * 0.76 + Double(carIndex) * 0.14
            car.enumerateChildNodes { node, _ in
                guard node.name?.hasPrefix(lightNodePrefix) == true,
                      let light = node.light else {
                    return
                }

                let flashes = SCNAction.sequence([
                    ramp(light, to: 240, duration: 0.11),
                    .wait(duration: 0.16),
                    ramp(light, to: 0, duration: 0.08),
                    .wait(duration: 0.13),
                    ramp(light, to: 240, duration: 0.13),
                    .wait(duration: 0.34),
                    ramp(light, to: 0, duration: 0.18)
                ])
                node.runAction(
                    .sequence([.wait(duration: startTime), flashes]),
                    forKey: "cinematicHeadlightFlash"
                )
            }
        }
    }

    private static func ramp(
        _ light: SCNLight,
        to targetIntensity: CGFloat,
        duration: Double
    ) -> SCNAction {
        var startingIntensity: CGFloat?
        return SCNAction.customAction(duration: duration) { _, elapsedTime in
            let progress = min(max(Double(elapsedTime) / duration, 0), 1)
            let easedProgress = progress * progress * (3 - 2 * progress)
            let start = startingIntensity ?? light.intensity
            startingIntensity = start
            light.intensity = start
                + (targetIntensity - start) * CGFloat(easedProgress)
        }
    }
}
