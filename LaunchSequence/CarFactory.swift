import SceneKit

enum CarFactory {
    enum ModelError: LocalizedError {
        case missingResource(String)
        case unreadableResource(String, String)
        case invalidGeometry(String)

        var errorDescription: String? {
            switch self {
            case .missingResource(let name):
                return "Le modèle USDZ « \(name) » est absent du bundle de l’application."
            case .unreadableResource(let name, let reason):
                return "Le modèle USDZ « \(name) » n’a pas pu être chargé : \(reason)"
            case .invalidGeometry(let name):
                return "Le modèle USDZ « \(name) » ne contient pas de géométrie exploitable."
            }
        }
    }

    private struct Bounds {
        var minimum: SCNVector3
        var maximum: SCNVector3

        var width: Float { maximum.x - minimum.x }
        var height: Float { maximum.y - minimum.y }
        var depth: Float { maximum.z - minimum.z }
        var center: SCNVector3 {
            SCNVector3(
                (minimum.x + maximum.x) / 2,
                (minimum.y + maximum.y) / 2,
                (minimum.z + maximum.z) / 2
            )
        }
    }

    /// Construit (ou récupère depuis le cache partagé) le nœud 3D complet
    /// d'une voiture, prêt à être ajouté à une scène.
    ///
    /// Le décodage effectif du fichier USDZ ne se produit qu'une seule fois
    /// par modèle pour toute la durée de vie de l'application : les appels
    /// suivants, y compris depuis d'autres sections (menu, showroom, garage,
    /// lobby, conduite, miniatures), réutilisent le nœud déjà importé via
    /// `VehicleModelCache` et se contentent d'un clone léger + d'un calcul
    /// de transform, ce qui est très peu coûteux.
    ///
    /// Peut être appelée depuis le thread principal ou depuis un thread
    /// secondaire : elle ne touche jamais une scène déjà affichée par un
    /// `SCNView` en cours de rendu, elle ne fait que construire un nœud
    /// détaché que l'appelant est libre d'attacher ensuite où il le souhaite.
    static func makeCar(for definition: CarDefinition) throws -> SCNNode {
        let filename = definition.modelResourceName

        let modelRoot: SCNNode
        do {
            modelRoot = try VehicleModelCache.shared.templateClone(filename: filename) { name in
                try loadImportedRoot(filename: name)
            }
        } catch let error as ModelError {
            throw error
        } catch {
            throw ModelError.unreadableResource(filename, error.localizedDescription)
        }

        let model = SCNNode()
        model.addChildNode(modelRoot)

        guard let originalBounds = bounds(of: model) else {
            throw ModelError.invalidGeometry(filename)
        }

        let axisCorrection: Float = originalBounds.width > originalBounds.depth ? .pi / 2 : 0
        modelRoot.eulerAngles.y += axisCorrection + definition.yawAdjustment

        guard let orientedBounds = bounds(of: model) else {
            throw ModelError.invalidGeometry(filename)
        }

        let sourceLength = max(orientedBounds.width, orientedBounds.depth)
        guard sourceLength.isFinite, sourceLength > 0, orientedBounds.height > 0 else {
            throw ModelError.invalidGeometry(filename)
        }

        let scale = Float(definition.targetLength) / sourceLength
        model.scale = SCNVector3(scale, scale, scale)
        let center = orientedBounds.center
        model.position = SCNVector3(
            -center.x * scale,
            -orientedBounds.minimum.y * scale,
            -center.z * scale
        )

        let car = SCNNode()
        car.name = definition.id
        car.addChildNode(model)
        return car
    }

    /// Lecture + décodage effectifs d'un fichier USDZ depuis le bundle.
    ///
    /// C'est la seule fonction de ce fichier qui touche réellement le disque
    /// et le décodeur USDZ ; elle est volontairement isolée pour n'être
    /// invoquée qu'une fois par modèle, via `VehicleModelCache`. Peut être
    /// appelée en toute sécurité depuis un thread secondaire : elle ne crée
    /// qu'un graphe de nœuds détaché, jamais attaché à un `SCNView` actif.
    private static func loadImportedRoot(filename: String) throws -> SCNNode {
        guard let url = Bundle.main.url(
            forResource: filename,
            withExtension: "usdz",
            subdirectory: "Vehicles"
        ) ?? Bundle.main.url(
            forResource: filename,
            withExtension: "usdz",
            subdirectory: "Resources/Vehicles"
        ) ?? Bundle.main.url(forResource: filename, withExtension: "usdz") else {
            throw ModelError.missingResource(filename)
        }

        let importedScene: SCNScene
        do {
            importedScene = try SCNScene(url: url, options: nil)
        } catch {
            throw ModelError.unreadableResource(filename, error.localizedDescription)
        }

        // Le nœud stocké dans le cache est un clone détaché de la scène
        // importée : il ne retient pas la SCNScene temporaire ni ses
        // ressources de chargement, uniquement la géométrie utile.
        return importedScene.rootNode.clone()
    }

    private static func bounds(of root: SCNNode) -> Bounds? {
        let greatest = Float.greatestFiniteMagnitude
        var minimum = SCNVector3(greatest, greatest, greatest)
        var maximum = SCNVector3(-greatest, -greatest, -greatest)
        var foundGeometry = false

        func includeGeometry(on node: SCNNode) {
            guard let geometry = node.geometry else { return }
            let (geometryMinimum, geometryMaximum) = geometry.boundingBox
            let corners = [
                SCNVector3(geometryMinimum.x, geometryMinimum.y, geometryMinimum.z),
                SCNVector3(geometryMinimum.x, geometryMinimum.y, geometryMaximum.z),
                SCNVector3(geometryMinimum.x, geometryMaximum.y, geometryMinimum.z),
                SCNVector3(geometryMinimum.x, geometryMaximum.y, geometryMaximum.z),
                SCNVector3(geometryMaximum.x, geometryMinimum.y, geometryMinimum.z),
                SCNVector3(geometryMaximum.x, geometryMinimum.y, geometryMaximum.z),
                SCNVector3(geometryMaximum.x, geometryMaximum.y, geometryMinimum.z),
                SCNVector3(geometryMaximum.x, geometryMaximum.y, geometryMaximum.z)
            ]

            for corner in corners {
                let point = node.convertPosition(corner, to: root)
                minimum.x = min(minimum.x, point.x)
                minimum.y = min(minimum.y, point.y)
                minimum.z = min(minimum.z, point.z)
                maximum.x = max(maximum.x, point.x)
                maximum.y = max(maximum.y, point.y)
                maximum.z = max(maximum.z, point.z)
            }
            foundGeometry = true
        }

        includeGeometry(on: root)
        root.enumerateChildNodes { node, _ in
            includeGeometry(on: node)
        }

        guard foundGeometry else { return nil }
        let values = [
            minimum.x, minimum.y, minimum.z,
            maximum.x, maximum.y, maximum.z
        ]
        guard values.allSatisfy({ $0.isFinite }) else { return nil }
        return Bounds(minimum: minimum, maximum: maximum)
    }
}
