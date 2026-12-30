import SwiftUI

/// The main menu's navigation destinations, including sections not yet
/// implemented. Unavailable sections remain visible and clearly marked.
enum MenuSection: String, CaseIterable, Identifiable {
    case garage
    case openWorld
    case dealerships
    case racesAndEvents
    case customization
    case upgrades
    case map
    case settings
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garage: return "Showroom & Garage"
        case .dealerships: return "Concessions"
        case .openWorld: return "Monde ouvert"
        case .racesAndEvents: return "Courses & activités"
        case .customization: return "Personnalisation"
        case .upgrades: return "Améliorations"
        case .map: return "Carte"
        case .settings: return "Paramètres"
        case .profile: return "Profil"
        }
    }

    var subtitle: String {
        switch self {
        case .garage: return "Inspecter vos véhicules en 3D et interagir avec eux"
        case .openWorld: return "Conduire librement dans la scène active"
        case .dealerships: return "Acheter de nouveaux véhicules (prochaine étape)"
        case .racesAndEvents: return "Défis chronométrés et événements"
        case .customization: return "Peinture, jantes, étriers et finitions"
        case .upgrades: return "Optimisations moteur, freinage et châssis"
        case .map: return "Navigation globale de la ville et des zones"
        case .settings: return "Graphismes, audio et icônes de l'application"
        case .profile: return "Progression, garage et statistiques"
        }
    }

    var systemImageName: String {
        switch self {
        case .garage: return "car.side.fill"
        case .dealerships: return "building.2.fill"
        case .openWorld: return "map.fill"
        case .racesAndEvents: return "flag.checkered"
        case .customization: return "paintbrush.fill"
        case .upgrades: return "bolt.fill"
        case .map: return "location.north.line.fill"
        case .settings: return "gearshape.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }

    var accentGradientColors: [Color] {
        switch self {
        case .garage:
            return [Color(red: 0.24, green: 0.05, blue: 0.07), Color(red: 0.07, green: 0.07, blue: 0.09)]
        case .openWorld:
            return [Color(red: 0.06, green: 0.16, blue: 0.24), Color(red: 0.05, green: 0.07, blue: 0.10)]
        case .settings:
            return [Color(red: 0.14, green: 0.15, blue: 0.18), Color(red: 0.06, green: 0.06, blue: 0.08)]
        case .racesAndEvents:
            return [Color(red: 0.20, green: 0.10, blue: 0.04), Color(red: 0.06, green: 0.06, blue: 0.07)]
        default:
            return [Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.05, green: 0.05, blue: 0.07)]
        }
    }

    /// Keep unavailable sections visibly marked until their screens exist.
    var isImplemented: Bool { self == .settings || self == .openWorld || self == .garage }
}
