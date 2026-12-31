import Foundation

/// État réel de disponibilité des ressources externes dans le bundle.
///
/// Permet à toute l'application de fonctionner proprement et honnêtement
/// lorsque `AUTODROME/Resources/` est volontairement absent ou incomplet.
enum VehicleResourceAvailability {
    static func hasUSZModel(resourceName: String) -> Bool {
        Bundle.main.url(forResource: resourceName, withExtension: "usdz", subdirectory: "Vehicles") != nil
            || Bundle.main.url(forResource: resourceName, withExtension: "usdz", subdirectory: "Resources/Vehicles") != nil
            || Bundle.main.url(forResource: resourceName, withExtension: "usdz") != nil
    }

    static func hasAudio(resourceName: String) -> Bool {
        Bundle.main.url(forResource: resourceName, withExtension: "wav", subdirectory: "Audio") != nil
            || Bundle.main.url(forResource: resourceName, withExtension: "wav", subdirectory: "Resources/Audio") != nil
            || Bundle.main.url(forResource: resourceName, withExtension: "wav") != nil
    }

    static var availableVehicleModelCount: Int {
        VehicleCatalog.activeVehicles.filter { hasUSZModel(resourceName: $0.modelResourceName) }.count
    }

    static var availableAudioAssetCount: Int {
        let names = [
            "showroom_ambience",
            "mechanical_cues",
            "camera_orbit_whooshes",
            "corvette_v8_engine",
            "lexus_lfa_v10_engine",
            "mclaren_solus_v10_engine"
        ]
        return names.filter { hasAudio(resourceName: $0) }.count
    }
}
