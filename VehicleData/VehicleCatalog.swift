import Foundation
import SceneKit

/// Caractéristiques physiques de base d'un véhicule avant améliorations.
struct VehicleBasePhysics: Equatable {
    let massKg: CGFloat
    let baseEngineForce: CGFloat
    let baseBrakingForce: CGFloat
    let wheelRadius: CGFloat
    let frontAxleZ: Float
    let rearAxleZ: Float
    let trackHalfWidth: Float
    let suspensionStiffness: CGFloat
    let suspensionCompression: CGFloat
    let suspensionDamping: CGFloat
    let maxSuspensionTravel: CGFloat
    let baseFrictionSlip: CGFloat
    let maxSteeringAngleRad: Float
}

/// Angle de caméra de présentation prédéfini pour une voiture dans le garage/lobby.
struct VehicleCameraPreset: Equatable {
    /// Décalage de la caméra par rapport à l'emplacement du véhicule (repère local voiture).
    let localOffset: SCNVector3
    /// Point regardé par la caméra par rapport à l'emplacement du véhicule (repère local voiture).
    let localLookAtOffset: SCNVector3
    /// Champ de vision (degrés) pour la présentation esthétique.
    let fieldOfView: CGFloat
    /// Orientation de présentation par défaut (radians, autour de Y).
    let presentationYawOffset: Float

    static func == (lhs: VehicleCameraPreset, rhs: VehicleCameraPreset) -> Bool {
        lhs.localOffset.x == rhs.localOffset.x
            && lhs.localOffset.y == rhs.localOffset.y
            && lhs.localOffset.z == rhs.localOffset.z
            && lhs.localLookAtOffset.x == rhs.localLookAtOffset.x
            && lhs.localLookAtOffset.y == rhs.localLookAtOffset.y
            && lhs.localLookAtOffset.z == rhs.localLookAtOffset.z
            && lhs.fieldOfView == rhs.fieldOfView
            && lhs.presentationYawOffset == rhs.presentationYawOffset
    }
}

/// Fiche technique centrale et extensible d'un véhicule AUTODROME.
///
/// Ajouter un véhicule ici suffit à le rendre exploitable par le catalogue,
/// le garage, la sélection du lobby et la physique de conduite.
struct VehicleSpec: Identifiable {
    let id: String
    let displayName: String
    let manufacturer: String
    let year: Int
    let category: String
    let modelResourceName: String
    let licenseSummary: String
    let basePhysics: VehicleBasePhysics
    let defaultCameraPreset: VehicleCameraPreset
    let capabilities: VehicleCapabilities
    let carDefinition: CarDefinition
}

enum VehicleCatalog {
    /// Catalogue des 3 véhicules actifs sous licence CC BY 4.0.
    /// Les 3 modèles CC BY-NC restent volontairement exclus.
    static let activeVehicles: [VehicleSpec] = [
        VehicleSpec(
            id: "corvette-c8-stingray",
            displayName: "Chevrolet Corvette C8 Stingray",
            manufacturer: "Chevrolet",
            year: 2019,
            category: "Supercar GT",
            modelResourceName: "2019_Chevrolet_Corvette_C8_Stingray",
            licenseSummary: "CC BY 4.0",
            basePhysics: VehicleBasePhysics(
                massKg: 1_530,
                baseEngineForce: 3_950,
                baseBrakingForce: 3_400,
                wheelRadius: 0.35,
                frontAxleZ: 1.32,
                rearAxleZ: -1.36,
                trackHalfWidth: 0.78,
                suspensionStiffness: 58,
                suspensionCompression: 4.5,
                suspensionDamping: 5.4,
                maxSuspensionTravel: 0.26,
                baseFrictionSlip: 1.72,
                maxSteeringAngleRad: 0.42
            ),
            defaultCameraPreset: VehicleCameraPreset(
                localOffset: SCNVector3(x: 3.1, y: 1.35, z: 4.4),
                localLookAtOffset: SCNVector3(x: 0, y: 0.62, z: 0.15),
                fieldOfView: 38,
                presentationYawOffset: 0
            ),
            capabilities: .baselineShowroom,
            carDefinition: CarDefinition.signatureThree[0]
        ),
        VehicleSpec(
            id: "lexus-lfa",
            displayName: "Lexus LFA",
            manufacturer: "Lexus",
            year: 2011,
            category: "Supercar V10",
            modelResourceName: "lexus_lfa_patrol",
            licenseSummary: "CC BY 4.0",
            basePhysics: VehicleBasePhysics(
                massKg: 1_480,
                baseEngineForce: 4_150,
                baseBrakingForce: 3_550,
                wheelRadius: 0.34,
                frontAxleZ: 1.30,
                rearAxleZ: -1.30,
                trackHalfWidth: 0.76,
                suspensionStiffness: 62,
                suspensionCompression: 4.6,
                suspensionDamping: 5.6,
                maxSuspensionTravel: 0.24,
                baseFrictionSlip: 1.78,
                maxSteeringAngleRad: 0.42
            ),
            defaultCameraPreset: VehicleCameraPreset(
                localOffset: SCNVector3(x: -3.0, y: 1.30, z: 4.35),
                localLookAtOffset: SCNVector3(x: 0, y: 0.60, z: 0.10),
                fieldOfView: 37,
                presentationYawOffset: 0
            ),
            capabilities: .baselineShowroom,
            carDefinition: CarDefinition.signatureThree[1]
        ),
        VehicleSpec(
            id: "mclaren-solus-gt",
            displayName: "McLaren Solus GT",
            manufacturer: "McLaren",
            year: 2023,
            category: "Hypercar Piste",
            modelResourceName: "mclaren_solus_gt",
            licenseSummary: "CC BY 4.0",
            basePhysics: VehicleBasePhysics(
                massKg: 1_000,
                baseEngineForce: 4_750,
                baseBrakingForce: 4_200,
                wheelRadius: 0.36,
                frontAxleZ: 1.38,
                rearAxleZ: -1.38,
                trackHalfWidth: 0.84,
                suspensionStiffness: 78,
                suspensionCompression: 5.2,
                suspensionDamping: 6.4,
                maxSuspensionTravel: 0.18,
                baseFrictionSlip: 2.10,
                maxSteeringAngleRad: 0.38
            ),
            defaultCameraPreset: VehicleCameraPreset(
                localOffset: SCNVector3(x: 3.35, y: 1.18, z: 4.55),
                localLookAtOffset: SCNVector3(x: 0, y: 0.50, z: 0.05),
                fieldOfView: 36,
                presentationYawOffset: 0
            ),
            capabilities: .baselineSingleSeater,
            carDefinition: CarDefinition.signatureThree[2]
        )
    ]

    static func spec(for vehicleID: String) -> VehicleSpec? {
        activeVehicles.first(where: { $0.id == vehicleID })
    }

    static func spec(for definition: CarDefinition) -> VehicleSpec {
        spec(for: definition.id) ?? VehicleSpec(
            id: definition.id,
            displayName: definition.displayName,
            manufacturer: "Autodrome",
            year: 2024,
            category: "Automobile",
            modelResourceName: definition.modelResourceName,
            licenseSummary: "CC BY 4.0",
            basePhysics: VehicleBasePhysics(
                massKg: 1_450,
                baseEngineForce: 3_600,
                baseBrakingForce: 3_200,
                wheelRadius: 0.36,
                frontAxleZ: 1.28,
                rearAxleZ: -1.24,
                trackHalfWidth: 0.72,
                suspensionStiffness: 55,
                suspensionCompression: 4.4,
                suspensionDamping: 5.2,
                maxSuspensionTravel: 0.28,
                baseFrictionSlip: 1.65,
                maxSteeringAngleRad: 0.42
            ),
            defaultCameraPreset: VehicleCameraPreset(
                localOffset: SCNVector3(x: 3.1, y: 1.35, z: 4.4),
                localLookAtOffset: SCNVector3(x: 0, y: 0.6, z: 0),
                fieldOfView: 38,
                presentationYawOffset: 0
            ),
            capabilities: .baselineShowroom,
            carDefinition: definition
        )
    }
}
