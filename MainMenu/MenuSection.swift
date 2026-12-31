import SwiftUI

/// Destinations de navigation du menu principal AUTODROME.
///
/// Toutes les sections implémentées en Phase 2 sont activées ; les sections
/// futures (Courses & Carte) restent honnêtement marquées comme à venir.
enum MenuSection: String, CaseIterable, Identifiable {
    case garage
    case collection
    case dealerships
    case customization
    case upgrades
    case garages
    case openWorld
    case settings
    case racesAndEvents
    case map

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garage: return "Showroom & Garage"
        case .collection: return "Collection"
        case .dealerships: return "Concessions"
        case .customization: return "Personnalisation"
        case .upgrades: return "Atelier"
        case .garages: return "Garages"
        case .openWorld: return "Monde ouvert"
        case .settings: return "Paramètres"
        case .racesAndEvents: return "Courses & activités"
        case .map: return "Carte"
        }
    }

    var subtitle: String {
        switch self {
        case .garage: return "Inspecter vos véhicules en 3D et interagir avec eux"
        case .collection: return "Gérer vos exemplaires, état mécanique et transferts"
        case .dealerships: return "Découvrir et acheter de nouveaux véhicules"
        case .customization: return "Peinture, finitions PBR, jantes, étriers et vitres"
        case .upgrades: return "Améliorations moteur, châssis et réglages réels"
        case .garages: return "Débloquer, agrandir et assigner vos garages"
        case .openWorld: return "Conduire librement avec vos réglages actifs"
        case .settings: return "Graphismes, ressources et icônes de l'application"
        case .racesAndEvents: return "Défis chronométrés (Phase suivante)"
        case .map: return "Navigation globale de la ville (Phase suivante)"
        }
    }

    var systemImageName: String {
        switch self {
        case .garage: return "car.side.fill"
        case .collection: return "square.grid.2x2.fill"
        case .dealerships: return "building.2.fill"
        case .customization: return "paintbrush.fill"
        case .upgrades: return "wrench.and.screwdriver.fill"
        case .garages: return "house.fill"
        case .openWorld: return "road.lanes"
        case .settings: return "gearshape.fill"
        case .racesAndEvents: return "flag.checkered"
        case .map: return "location.north.line.fill"
        }
    }

    var accentGradientColors: [Color] {
        switch self {
        case .garage:
            return [Color(red: 0.24, green: 0.05, blue: 0.07), Color(red: 0.07, green: 0.07, blue: 0.09)]
        case .collection:
            return [Color(red: 0.08, green: 0.14, blue: 0.22), Color(red: 0.05, green: 0.06, blue: 0.09)]
        case .dealerships:
            return [Color(red: 0.20, green: 0.14, blue: 0.05), Color(red: 0.06, green: 0.06, blue: 0.08)]
        case .customization:
            return [Color(red: 0.18, green: 0.06, blue: 0.22), Color(red: 0.06, green: 0.05, blue: 0.09)]
        case .upgrades:
            return [Color(red: 0.22, green: 0.08, blue: 0.04), Color(red: 0.06, green: 0.06, blue: 0.08)]
        case .garages:
            return [Color(red: 0.06, green: 0.18, blue: 0.14), Color(red: 0.05, green: 0.07, blue: 0.08)]
        case .openWorld:
            return [Color(red: 0.06, green: 0.16, blue: 0.24), Color(red: 0.05, green: 0.07, blue: 0.10)]
        case .settings:
            return [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.06, green: 0.06, blue: 0.08)]
        default:
            return [Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.05, green: 0.05, blue: 0.07)]
        }
    }

    var isImplemented: Bool {
        switch self {
        case .racesAndEvents, .map:
            return false
        default:
            return true
        }
    }
}
