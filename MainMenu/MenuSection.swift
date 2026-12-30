import Foundation

/// Every future section of AUTODROME's main menu. Listing them all
/// now — even though almost none are built yet — is what lets
/// `MainMenuView` lay out the real, final menu structure today instead
/// of a throwaway placeholder that gets rebuilt later.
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

    /// Nothing is wired up to a real screen yet. Flip this to `true`
    /// section by section as each one gets built, instead of adding a
    /// new enum or menu layout.
    var isImplemented: Bool { false }
}
