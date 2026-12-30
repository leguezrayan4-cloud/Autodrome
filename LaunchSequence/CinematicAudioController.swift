import SceneKit

enum CinematicAudioController {
    enum AudioError: LocalizedError {
        case missingResource(String)
        case unreadableResource(String)
        case unexpectedVehicleCount

        var errorDescription: String? {
            switch self {
            case .missingResource(let name):
                return "Le fichier audio « \(name).wav » est absent du bundle."
            case .unreadableResource(let name):
                return "Le fichier audio « \(name).wav » ne peut pas être lu."
            case .unexpectedVehicleCount:
                return "Le nombre de pistes moteur ne correspond pas aux voitures."
            }
        }
    }

    static func run(scene: SCNScene, cars: [SCNNode], cameraNode: SCNNode) throws {
        guard cars.count == CarDefinition.signatureThree.count else {
            throw AudioError.unexpectedVehicleCount
        }

        for (car, definition) in zip(cars, CarDefinition.signatureThree) {
            let source = try makeSource(
                definition.engineAudioResourceName,
                positional: true,
                volume: engineVolume(for: definition)
            )
            car.runAction(
                .playAudio(source, waitForCompletion: false),
                forKey: "cinematicEngineSound"
            )
        }

        let ambience = try makeSource(
            "showroom_ambience",
            positional: false,
            volume: 0.14
        )
        let mechanicalCues = try makeSource(
            "mechanical_cues",
            positional: false,
            volume: 0.22
        )
        let cameraWhooshes = try makeSource(
            "camera_orbit_whooshes",
            positional: false,
            volume: 0.16
        )

        scene.rootNode.runAction(
            .playAudio(ambience, waitForCompletion: false),
            forKey: "cinematicAmbience"
        )
        scene.rootNode.runAction(
            .playAudio(mechanicalCues, waitForCompletion: false),
            forKey: "cinematicMechanicalCues"
        )
        cameraNode.runAction(
            .playAudio(cameraWhooshes, waitForCompletion: false),
            forKey: "cinematicCameraWhooshes"
        )
    }

    private static func makeSource(
        _ name: String,
        positional: Bool,
        volume: Float
    ) throws -> SCNAudioSource {
        guard let url = Bundle.main.url(
            forResource: name,
            withExtension: "wav",
            subdirectory: "Audio"
        ) else {
            throw AudioError.missingResource(name)
        }
        guard let source = SCNAudioSource(url: url) else {
            throw AudioError.unreadableResource(name)
        }

        source.isPositional = positional
        source.loops = false
        source.volume = volume
        source.reverbAmount = positional ? 0.08 : 0.12
        source.rate = 1.0
        source.load()
        return source
    }

    private static func engineVolume(for definition: CarDefinition) -> Float {
        switch definition.id {
        case "corvette-c8-stingray":
            return 0.50
        case "lexus-lfa":
            return 0.46
        case "mclaren-solus-gt":
            return 0.48
        default:
            return 0.48
        }
    }
}
