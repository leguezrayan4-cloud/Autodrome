import Foundation
import SceneKit
import UIKit

/// Rapport honnête des modifications réellement appliquées au nœud 3D chargé.
struct CustomizationApplyReport: Equatable {
    var paintApplied = false
    var glassTintApplied = false
    var caliperApplied = false
    var wheelFinishApplied = false
    var rideHeightApplied = false
    var underglowApplied = false
}

/// Applique une personnalisation visuelle à un véhicule SceneKit **sans jamais
/// altérer les matériaux partagés** dans `VehicleModelCache.shared`.
///
/// Chaque matériau modifié est cloné individuellement avant mutation, afin que
/// deux voitures du même modèle conservent des apparences totalement indépendantes.
enum VehicleCustomizationApplier {
    private static let underglowNodeName = "autodromeUnderglowLight"

    @discardableResult
    static func apply(
        _ snapshot: VehicleCustomizationSnapshot,
        to carRoot: SCNNode,
        basePositionY: Float = 0
    ) -> CustomizationApplyReport {
        var report = CustomizationApplyReport()
        let parts = VehiclePartResolver.resolve(in: carRoot)

        // 1. Peinture carrosserie & finition PBR
        if let hex = snapshot.paintHex, let color = UIColor(hexString: hex), !parts.paintMaterials.isEmpty {
            let finish = PaintFinish(rawValue: snapshot.paintFinish ?? "") ?? .gloss
            let brightness = CGFloat(snapshot.paintBrightness ?? 1.0)
            let tinted = adjustedColor(color, brightness: brightness)

            cloneAndApply(targetMaterials: parts.paintMaterials, on: carRoot) { mat in
                mat.lightingModel = .physicallyBased
                mat.diffuse.contents = tinted
                mat.roughness.contents = finish.roughness
                mat.metalness.contents = finish.metalness
            }
            report.paintApplied = true
        }

        // 2. Teinte des vitres
        if let tintOpacity = snapshot.glassTintOpacity, !parts.glassMaterials.isEmpty {
            let clamped = CGFloat(min(max(tintOpacity, 0.15), 0.96))
            cloneAndApply(targetMaterials: parts.glassMaterials, on: carRoot) { mat in
                mat.diffuse.contents = UIColor(white: 0.04, alpha: clamped)
                mat.transparency = 1.0 - clamped * 0.65
            }
            report.glassTintApplied = true
        }

        // 3. Couleur des étriers de frein
        if let caliperHex = snapshot.caliperColorHex,
           let caliperColor = UIColor(hexString: caliperHex),
           !parts.caliperNodes.isEmpty {
            for node in parts.caliperNodes {
                guard let geometry = node.geometry else { continue }
                let clonedMaterials = geometry.materials.map { mat -> SCNMaterial in
                    let copy = mat.copy() as? SCNMaterial ?? mat
                    copy.diffuse.contents = caliperColor
                    copy.metalness.contents = 0.65
                    copy.roughness.contents = 0.28
                    return copy
                }
                geometry.materials = clonedMaterials
            }
            report.caliperApplied = true
        }

        // 4. Finition des jantes (si des nœuds de roues indépendants sont résolus)
        if let wheelHex = snapshot.wheelFinishHex,
           let wheelColor = UIColor(hexString: wheelHex),
           !parts.wheelNodes.isEmpty {
            for wheel in parts.wheelNodes {
                wheel.enumerateChildNodes { child, _ in
                    guard let geometry = child.geometry else { return }
                    let matName = (geometry.firstMaterial?.name ?? "").lowercased()
                    if matName.contains("tire") || matName.contains("tyre") || matName.contains("rubber") {
                        return
                    }
                    geometry.materials = geometry.materials.map { mat in
                        let copy = mat.copy() as? SCNMaterial ?? mat
                        copy.diffuse.contents = wheelColor
                        copy.metalness.contents = 0.85
                        copy.roughness.contents = 0.26
                        return copy
                    }
                }
            }
            report.wheelFinishApplied = true
        }

        // 5. Hauteur de caisse (réelle sur l'axe Y, bornée pour ne pas traverser le sol)
        if let rideOffset = snapshot.rideHeightOffset {
            let clamped = Float(min(max(rideOffset, -0.055), 0.045))
            carRoot.position.y = basePositionY + clamped
            report.rideHeightApplied = true
        }

        // 6. Éclairage sous caisse (véritable SCNLight attaché au véhicule)
        carRoot.childNode(withName: underglowNodeName, recursively: false)?.removeFromParentNode()
        if snapshot.underglowEnabled == true {
            let color = snapshot.underglowColorHex.flatMap { UIColor(hexString: $0) }
                ?? UIColor(red: 1.0, green: 0.16, blue: 0.16, alpha: 1.0)
            let light = SCNLight()
            light.type = .omni
            light.color = color
            light.intensity = 240
            light.attenuationStartDistance = 0.4
            light.attenuationEndDistance = 3.6
            light.castsShadow = false

            let lightNode = SCNNode()
            lightNode.name = underglowNodeName
            lightNode.position = SCNVector3(0, 0.22, 0)
            lightNode.light = light
            carRoot.addChildNode(lightNode)
            report.underglowApplied = true
        }

        return report
    }

    private static func cloneAndApply(
        targetMaterials: [SCNMaterial],
        on root: SCNNode,
        mutate: (SCNMaterial) -> Void
    ) {
        let targets = Set(targetMaterials.map { ObjectIdentifier($0) })
        var clonedMap: [ObjectIdentifier: SCNMaterial] = [:]

        func process(_ node: SCNNode) {
            guard let geometry = node.geometry else { return }
            var changed = false
            let newMaterials = geometry.materials.map { mat -> SCNMaterial in
                let key = ObjectIdentifier(mat)
                guard targets.contains(key) else { return mat }
                changed = true
                if let existing = clonedMap[key] {
                    return existing
                }
                let copy = mat.copy() as? SCNMaterial ?? mat
                mutate(copy)
                clonedMap[key] = copy
                return copy
            }
            if changed {
                geometry.materials = newMaterials
            }
        }

        process(root)
        root.enumerateChildNodes { node, _ in
            process(node)
        }
    }

    private static func adjustedColor(_ color: UIColor, brightness: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if color.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            let clamped = min(max(b * brightness, 0.04), 1.0)
            return UIColor(hue: h, saturation: s, brightness: clamped, alpha: a)
        }
        return color
    }
}
