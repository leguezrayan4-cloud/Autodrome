import Foundation
import SceneKit

struct SavedVehicleTransform: Codable {
    let positionX: Double
    let positionY: Double
    let positionZ: Double
    let yaw: Double

    init(position: SCNVector3, yaw: Float) {
        positionX = Double(position.x)
        positionY = Double(position.y)
        positionZ = Double(position.z)
        self.yaw = Double(yaw)
    }

    var scenePosition: SCNVector3 {
        SCNVector3(Float(positionX), Float(positionY), Float(positionZ))
    }

    var sceneYaw: Float {
        Float(yaw)
    }

    var isValid: Bool {
        [positionX, positionY, positionZ, yaw].allSatisfy {
            $0.isFinite && abs($0) < 10_000
        }
    }
}

struct DrivingSaveStore {
    enum SaveError: LocalizedError {
        case invalidVehicleID
        case invalidTransform
        case unreadableSave(String)
        case encodingFailed(String)

        var errorDescription: String? {
            switch self {
            case .invalidVehicleID:
                return "L’identifiant du véhicule à sauvegarder est invalide."
            case .invalidTransform:
                return "La position du véhicule ne peut pas être sauvegardée."
            case .unreadableSave(let reason):
                return "La sauvegarde de conduite est illisible : \(reason)"
            case .encodingFailed(let reason):
                return "La position du véhicule n’a pas pu être sauvegardée : \(reason)"
            }
        }
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let keyPrefix = "autodrome.driving.transform."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(vehicleID: String) throws -> SavedVehicleTransform? {
        guard Self.isValidVehicleID(vehicleID) else {
            throw SaveError.invalidVehicleID
        }
        guard let data = defaults.data(forKey: keyPrefix + vehicleID) else {
            return nil
        }

        let transform: SavedVehicleTransform
        do {
            transform = try decoder.decode(SavedVehicleTransform.self, from: data)
        } catch {
            throw SaveError.unreadableSave(error.localizedDescription)
        }
        guard transform.isValid else {
            throw SaveError.unreadableSave("Les coordonnées contiennent une valeur invalide.")
        }
        return transform
    }

    func save(vehicleID: String, transform: SavedVehicleTransform) throws {
        guard Self.isValidVehicleID(vehicleID) else {
            throw SaveError.invalidVehicleID
        }
        guard transform.isValid else {
            throw SaveError.invalidTransform
        }

        do {
            defaults.set(try encoder.encode(transform), forKey: keyPrefix + vehicleID)
        } catch {
            throw SaveError.encodingFailed(error.localizedDescription)
        }
    }

    private static func isValidVehicleID(_ vehicleID: String) -> Bool {
        !vehicleID.isEmpty
            && vehicleID.range(of: #"^[a-z0-9-]+$"#, options: .regularExpression) != nil
    }
}
