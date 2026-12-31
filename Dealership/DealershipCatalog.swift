import Foundation

/// Fiche commerciale et technique d'un véhicule au concessionnaire AUTODROME.
///
/// Ne crée aucun modèle automobile fictif : seules les entrées réelles de
/// `VehicleCatalog.activeVehicles` sont référencées.
struct DealershipListing: Identifiable {
    let spec: VehicleSpec
    let price: Int
    let requiredLevel: Int
    let horsepower: Int
    let torqueNm: Int
    let drivetrain: String
    let engineLayout: String
    let zeroToHundredSec: Double

    var id: String { spec.id }

    var is3DModelAvailable: Bool {
        VehicleResourceAvailability.hasUSZModel(resourceName: spec.modelResourceName)
    }

    var isAudioAvailable: Bool {
        VehicleResourceAvailability.hasAudio(resourceName: spec.carDefinition.engineAudioResourceName)
    }
}

enum DealershipCatalog {
    static var listings: [DealershipListing] {
        VehicleCatalog.activeVehicles.map { spec in
            let meta = technicalMetadata(for: spec.id)
            return DealershipListing(
                spec: spec,
                price: EconomyConfig.vehiclePrice(for: spec.id),
                requiredLevel: EconomyConfig.requiredLevel(for: spec.id),
                horsepower: meta.hp,
                torqueNm: meta.torqueNm,
                drivetrain: meta.drivetrain,
                engineLayout: meta.engine,
                zeroToHundredSec: meta.zeroToHundred
            )
        }
    }

    private static func technicalMetadata(for vehicleID: String) -> (hp: Int, torqueNm: Int, drivetrain: String, engine: String, zeroToHundred: Double) {
        switch vehicleID {
        case "corvette-c8-stingray":
            return (495, 637, "Propulsion (RWD)", "V8 atmosphérique 6.2L", 3.0)
        case "lexus-lfa":
            return (560, 480, "Propulsion (RWD)", "V10 atmosphérique 4.8L", 3.7)
        case "mclaren-solus-gt":
            return (829, 650, "Propulsion (RWD)", "V10 atmosphérique 5.2L", 2.5)
        default:
            return (400, 450, "Propulsion (RWD)", "Thermique", 4.0)
        }
    }
}
