import Foundation
import SceneKit

/// Cache partagé, unique pour toute l'application, des modèles USDZ importés.
///
/// Toutes les sections qui affichent une voiture (menu principal, showroom,
/// garage, lobby, monde de conduite, miniatures) passent par `CarFactory`,
/// qui lui-même s'appuie sur ce cache : un même fichier `.usdz` n'est donc
/// lu et décodé qu'une seule fois pour toute la durée de vie du processus,
/// quel que soit le nombre de sections qui l'utilisent ensuite.
///
/// Le coût réel (lecture disque + décodage de la géométrie USDZ) n'est payé
/// qu'au premier chargement d'un modèle donné. Chaque appelant suivant reçoit
/// un clone léger du nœud déjà importé : `SCNNode.clone()` duplique la
/// hiérarchie de nœuds mais PAS les géométries ni les matériaux sous-jacents
/// (ils restent partagés par référence), ce qui évite de conserver plusieurs
/// copies complètes de la même géométrie en mémoire.
///
/// Sécurité de concurrence : toutes les lectures/écritures de l'état interne
/// sont protégées par un seul verrou (`NSLock` + `NSCondition` pour
/// l'attente), et un verrou par-clé garantit qu'un même modèle ne peut jamais
/// être chargé deux fois en parallèle (« single-flight » loading) : si un
/// thread demande un modèle déjà en cours de chargement par un autre thread,
/// il attend simplement la fin de ce chargement au lieu d'en démarrer un
/// second.
final class VehicleModelCache {
    static let shared = VehicleModelCache()

    private init() {}

    private let condition = NSCondition()
    /// Nœuds racines déjà importés et prêts à être clonés, par nom de ressource.
    private var templates: [String: SCNNode] = [:]
    /// Noms de ressources actuellement en cours de chargement par un thread.
    private var loadingKeys: Set<String> = []
    /// Dernière erreur rencontrée pendant le chargement d'une clé, pour la
    /// relayer aux threads qui attendaient ce même chargement.
    private var loadErrors: [String: Error] = [:]

    /// Retourne un clone indépendant du modèle importé pour `filename`.
    ///
    /// Peut être appelée depuis n'importe quel thread (jamais le thread
    /// principal si possible, cette fonction peut bloquer le thread appelant
    /// le temps du décodage USDZ la toute première fois, ou le temps
    /// qu'un chargement concurrent déjà en cours se termine).
    func templateClone(filename: String, load: (String) throws -> SCNNode) throws -> SCNNode {
        condition.lock()

        // Cas déjà en cache : retour immédiat.
        if let cached = templates[filename] {
            condition.unlock()
            return cached.clone()
        }

        // Cas déjà en cours de chargement ailleurs : on attend ce chargement
        // au lieu d'en démarrer un second (empêche les chargements doublons).
        while loadingKeys.contains(filename) {
            condition.wait()
        }

        // Le chargement concurrent qu'on attendait a pu réussir entre-temps.
        if let cached = templates[filename] {
            condition.unlock()
            return cached.clone()
        }
        // ...ou a pu échouer : on retente nous-mêmes plutôt que de propager
        // indéfiniment l'échec d'un autre appelant.
        loadErrors[filename] = nil

        loadingKeys.insert(filename)
        condition.unlock()

        do {
            let imported = try load(filename)
            condition.lock()
            templates[filename] = imported
            loadingKeys.remove(filename)
            condition.broadcast()
            condition.unlock()
            return imported.clone()
        } catch {
            condition.lock()
            loadErrors[filename] = error
            loadingKeys.remove(filename)
            condition.broadcast()
            condition.unlock()
            throw error
        }
    }

    /// Vide le cache (libère les géométries conservées). Utile en réponse à
    /// un avertissement mémoire, ou pour les tests.
    func purgeAll() {
        condition.lock()
        templates.removeAll()
        condition.unlock()
    }

    /// Nombre de modèles distincts actuellement conservés en mémoire.
    var cachedModelCount: Int {
        condition.lock()
        defer { condition.unlock() }
        return templates.count
    }
}
