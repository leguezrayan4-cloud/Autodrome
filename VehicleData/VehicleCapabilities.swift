import Foundation

/// Décrit les capacités interactives et de personnalisation d'un véhicule.
///
/// Aucune pièce absente du modèle 3D ne doit être déclarée comme supportée.
struct VehicleCapabilities: Equatable, Codable {
    var supportsPaintCustomization: Bool
    var supportsGlassTint: Bool
    var supportsHeadlights: Bool
    var supportsTaillights: Bool
    var supportsDoors: Bool
    var supportsHood: Bool
    var supportsTrunk: Bool
    var supportsCanopy: Bool
    var supportsSeparateWheels: Bool
    var supportsSeparateCalipers: Bool
    var supportsSteeringWheel: Bool
    var supportsInteriorCamera: Bool
    var supportsUnderglow: Bool

    /// Capacités de repli prudentes tant que les modèles USDZ n'ont pas été
    /// normalisés et validés visuellement.
    static let baselineShowroom = VehicleCapabilities(
        supportsPaintCustomization: true,
        supportsGlassTint: false,
        supportsHeadlights: true,
        supportsTaillights: false,
        supportsDoors: false,
        supportsHood: false,
        supportsTrunk: false,
        supportsCanopy: false,
        supportsSeparateWheels: false,
        supportsSeparateCalipers: false,
        supportsSteeringWheel: false,
        supportsInteriorCamera: true,
        supportsUnderglow: true
    )

    static let baselineSingleSeater = VehicleCapabilities(
        supportsPaintCustomization: true,
        supportsGlassTint: false,
        supportsHeadlights: true,
        supportsTaillights: false,
        supportsDoors: false,
        supportsHood: false,
        supportsTrunk: false,
        supportsCanopy: false,
        supportsSeparateWheels: false,
        supportsSeparateCalipers: false,
        supportsSteeringWheel: false,
        supportsInteriorCamera: true,
        supportsUnderglow: true
    )
}
