import Foundation
import SceneKit

struct CarDefinition: Identifiable {
    let id: String
    let displayName: String
    let modelResourceName: String
    let targetLength: CGFloat
    let yawAdjustment: Float
    let headlightPositions: [SCNVector3]
    let engineAudioResourceName: String

    static let signatureThree: [CarDefinition] = [
        CarDefinition(
            id: "corvette-c8-stingray",
            displayName: "Chevrolet Corvette C8 Stingray",
            modelResourceName: "2019_Chevrolet_Corvette_C8_Stingray",
            targetLength: 4.63,
            yawAdjustment: .pi,
            headlightPositions: [
                SCNVector3(x: -0.742, y: 0.623, z: 1.785),
                SCNVector3(x: 0.742, y: 0.623, z: 1.785)
            ],
            engineAudioResourceName: "corvette_v8_engine"
        ),
        CarDefinition(
            id: "lexus-lfa",
            displayName: "Lexus LFA",
            modelResourceName: "lexus_lfa_patrol",
            targetLength: 4.505,
            yawAdjustment: 0,
            headlightPositions: [
                SCNVector3(x: -0.78, y: 0.574, z: 1.931),
                SCNVector3(x: 0.78, y: 0.574, z: 1.931)
            ],
            engineAudioResourceName: "lexus_lfa_v10_engine"
        ),
        CarDefinition(
            id: "mclaren-solus-gt",
            displayName: "McLaren Solus GT",
            modelResourceName: "mclaren_solus_gt",
            targetLength: 4.65,
            yawAdjustment: 0,
            headlightPositions: [
                SCNVector3(x: -0.68, y: 0.4, z: 1.79),
                SCNVector3(x: 0.68, y: 0.4, z: 1.79)
            ],
            engineAudioResourceName: "mclaren_solus_v10_engine"
        )
    ]
}
