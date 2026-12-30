import Foundation

struct CarDefinition: Identifiable {
    let id: String
    let displayName: String
    let modelResourceName: String
    let targetLength: CGFloat
    let yawAdjustment: Float

    static let signatureThree: [CarDefinition] = [
        CarDefinition(
            id: "corvette-c8-stingray",
            displayName: "Chevrolet Corvette C8 Stingray",
            modelResourceName: "2019_Chevrolet_Corvette_C8_Stingray",
            targetLength: 4.63,
            yawAdjustment: 0
        ),
        CarDefinition(
            id: "lexus-lfa",
            displayName: "Lexus LFA",
            modelResourceName: "lexus_lfa_patrol",
            targetLength: 4.505,
            yawAdjustment: 0
        ),
        CarDefinition(
            id: "mclaren-solus-gt",
            displayName: "McLaren Solus GT",
            modelResourceName: "mclaren_solus_gt",
            targetLength: 4.65,
            yawAdjustment: 0
        )
    ]
}
