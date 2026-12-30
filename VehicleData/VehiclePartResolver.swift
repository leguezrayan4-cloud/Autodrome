import Foundation
import SceneKit

/// Résultat de l'inspection réelle de la hiérarchie SceneKit d'un véhicule.
///
/// Ne crée jamais de faux nœuds : seules les pièces présentes dans le fichier
/// USDZ chargé sont référencées.
struct ResolvedVehicleParts {
    var paintMaterials: [SCNMaterial] = []
    var glassMaterials: [SCNMaterial] = []
    var wheelNodes: [SCNNode] = []
    var caliperNodes: [SCNNode] = []
    var doorNodes: [SCNNode] = []
    var hoodNodes: [SCNNode] = []
    var trunkNodes: [SCNNode] = []
    var canopyNodes: [SCNNode] = []
    var headlightNodes: [SCNNode] = []
    var taillightNodes: [SCNNode] = []
    var steeringWheelNodes: [SCNNode] = []

    /// Déduit les capacités réellement disponibles sur le modèle chargé.
    func derivedCapabilities(merging fallback: VehicleCapabilities) -> VehicleCapabilities {
        VehicleCapabilities(
            supportsPaintCustomization: !paintMaterials.isEmpty || fallback.supportsPaintCustomization,
            supportsGlassTint: !glassMaterials.isEmpty,
            supportsHeadlights: !headlightNodes.isEmpty || fallback.supportsHeadlights,
            supportsTaillights: !taillightNodes.isEmpty,
            supportsDoors: !doorNodes.isEmpty,
            supportsHood: !hoodNodes.isEmpty,
            supportsTrunk: !trunkNodes.isEmpty,
            supportsCanopy: !canopyNodes.isEmpty,
            supportsSeparateWheels: wheelNodes.count >= 4,
            supportsSeparateCalipers: !caliperNodes.isEmpty,
            supportsSteeringWheel: !steeringWheelNodes.isEmpty,
            supportsInteriorCamera: fallback.supportsInteriorCamera,
            supportsUnderglow: fallback.supportsUnderglow
        )
    }
}

enum VehiclePartResolver {
    static func resolve(in carRoot: SCNNode) -> ResolvedVehicleParts {
        var resolved = ResolvedVehicleParts()
        var seenPaintMaterials = Set<ObjectIdentifier>()
        var seenGlassMaterials = Set<ObjectIdentifier>()

        var matchedDoors = Set<ObjectIdentifier>()
        var matchedWheels = Set<ObjectIdentifier>()
        var matchedTrunks = Set<ObjectIdentifier>()
        var matchedHoods = Set<ObjectIdentifier>()

        carRoot.enumerateChildNodes { node, _ in
            let name = (node.name ?? "").lowercased()
            let nodeID = ObjectIdentifier(node)

            if name.contains("steering") || name.contains("volant") {
                resolved.steeringWheelNodes.append(node)
            } else if isWheelNodeName(name) && !hasAncestor(in: matchedWheels, for: node) {
                matchedWheels.insert(nodeID)
                resolved.wheelNodes.append(node)
            } else if name.contains("caliper") || name.contains("calliper") || name.contains("etrier") || name.contains("brake_disc") {
                resolved.caliperNodes.append(node)
            } else if isDoorNodeName(name) && !hasAncestor(in: matchedDoors, for: node) {
                matchedDoors.insert(nodeID)
                resolved.doorNodes.append(node)
            } else if isHoodNodeName(name) && !hasAncestor(in: matchedHoods, for: node) {
                matchedHoods.insert(nodeID)
                resolved.hoodNodes.append(node)
            } else if isTrunkNodeName(name) && !hasAncestor(in: matchedTrunks, for: node) {
                matchedTrunks.insert(nodeID)
                resolved.trunkNodes.append(node)
            } else if name.contains("canopy") {
                resolved.canopyNodes.append(node)
            } else if name.contains("headlight") || name.contains("headlamp") || name.contains("phare") || name == "lights" {
                resolved.headlightNodes.append(node)
            } else if name.contains("taillight") || name.contains("brakelight") || name.contains("rear_light") || name.contains("red_glass") {
                resolved.taillightNodes.append(node)
            }

            if let materials = node.geometry?.materials {
                for mat in materials {
                    let matName = (mat.name ?? "").lowercased()
                    let id = ObjectIdentifier(mat)
                    if matName.contains("glass") || matName.contains("window") || matName.contains("windshield") || matName.contains("vitre") {
                        if matName.contains("red_glass") || matName.contains("taillight") || matName.contains("brakelight") {
                            if !resolved.taillightNodes.contains(where: { $0 === node }) {
                                resolved.taillightNodes.append(node)
                            }
                        } else if seenGlassMaterials.insert(id).inserted {
                            resolved.glassMaterials.append(mat)
                        }
                    } else if matName.contains("paint") || matName.contains("carpaint") || matName.contains("body_paint") || matName.contains("car_paint") || matName.contains("body_color") {
                        if seenPaintMaterials.insert(id).inserted {
                            resolved.paintMaterials.append(mat)
                        }
                    } else if matName.contains("headlight") || matName.contains("headlamp") || matName.contains("phare") {
                        if !resolved.headlightNodes.contains(where: { $0 === node }) {
                            resolved.headlightNodes.append(node)
                        }
                    }
                }
            }
        }
        return resolved
    }

    private static func hasAncestor(in matchedSet: Set<ObjectIdentifier>, for node: SCNNode) -> Bool {
        var current = node.parent
        while let parent = current {
            if matchedSet.contains(ObjectIdentifier(parent)) {
                return true
            }
            current = parent.parent
        }
        return false
    }

    private static func isWheelNodeName(_ name: String) -> Bool {
        if name.contains("steering") || name.contains("arch") || name.contains("well") || name.contains("flywheel") {
            return false
        }
        return name.contains("wheel_fl")
            || name.contains("wheel_fr")
            || name.contains("wheel_rl")
            || name.contains("wheel_rr")
            || name.contains("front_left_wheel")
            || name.contains("front_right_wheel")
            || name.contains("rear_left_wheel")
            || name.contains("rear_right_wheel")
            || name == "wheel"
    }

    private static func isDoorNodeName(_ name: String) -> Bool {
        if name.contains("handle") || name.contains("mirror") || name.contains("panel_trim") {
            return false
        }
        return name.contains("door") || name.contains("porte")
    }

    private static func isHoodNodeName(_ name: String) -> Bool {
        name.contains("hood") || name.contains("bonnet") || name.contains("capot")
    }

    private static func isTrunkNodeName(_ name: String) -> Bool {
        name.contains("trunk") || name.contains("boot") || name.contains("coffre")
    }
}
