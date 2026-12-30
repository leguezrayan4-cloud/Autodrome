import Foundation

/// The main menu's navigation destinations, including sections not yet
/// implemented. Unavailable sections remain visible but disabled.
enum MenuSection: String, CaseIterable, Identifiable {
    case garage
    case dealerships
    case openWorld
    case racesAndEvents
    case customization
    case upgrades
    case map
    case settings
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garage: return "Garage"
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

    /// Keep unavailable sections visibly disabled until their screens exist.
    var isImplemented: Bool { self == .settings || self == .openWorld }
}
