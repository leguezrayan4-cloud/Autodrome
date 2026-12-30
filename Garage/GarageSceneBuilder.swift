import Foundation
import SceneKit
import UIKit

/// Construit le showroom 3D luxueux d'AUTODROME et y stationne réellement
/// chaque voiture à son emplacement `GarageSlot`.
enum GarageSceneBuilder {
    static func buildScene(parkedVehicles: [GarageParkedVehicle]) -> (scene: SCNScene, carNodes: [String: SCNNode], errors: [String]) {
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.032, green: 0.036, blue: 0.046, alpha: 1.0)
        scene.fogColor = UIColor(red: 0.035, green: 0.038, blue: 0.05, alpha: 1.0)
        scene.fogStartDistance = 14
        scene.fogEndDistance = 32

        addFloor(to: scene)
        addPodiumRings(to: scene)
        addArchitecture(to: scene)
        addLighting(to: scene)

        var carNodes: [String: SCNNode] = [:]
        var errors: [String] = []

        for parked in parkedVehicles {
            guard let spec = VehicleCatalog.spec(for: parked.vehicleID) else { continue }
            do {
                let carNode = try CarFactory.makeCar(for: spec.carDefinition)
                carNode.name = "garageCar-\(spec.id)"
                carNode.position = parked.slot.worldPosition
                carNode.eulerAngles.y = parked.slot.worldYaw + spec.defaultCameraPreset.presentationYawOffset
                CinematicHeadlightController.install(on: carNode, at: spec.carDefinition.headlightPositions)
                scene.rootNode.addChildNode(carNode)
                carNodes[spec.id] = carNode
            } catch {
                errors.append("\(spec.displayName) : \(error.localizedDescription)")
            }
        }

        return (scene, carNodes, errors)
    }

    private static func addFloor(to scene: SCNScene) {
        let floor = SCNFloor()
        floor.reflectivity = 0.34
        floor.reflectionFalloffStart = 0.5
        floor.reflectionFalloffEnd = 16.0

        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = makeEpoxyFloorTexture()
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat
        material.diffuse.contentsTransform = SCNMatrix4MakeScale(10, 10, 1)
        material.metalness.contents = 0.24
        material.roughness.contents = 0.22
        floor.firstMaterial = material

        let floorNode = SCNNode(geometry: floor)
        floorNode.name = "garageFloor"
        scene.rootNode.addChildNode(floorNode)
    }

    /// Plateformes circulaires subtiles avec liseré lumineux sous chaque emplacement.
    private static func addPodiumRings(to scene: SCNScene) {
        for (index, slot) in GarageSlot.starterSlots.enumerated() {
            let isHero = index == 0
            let radius: CGFloat = isHero ? 3.15 : 2.85

            let pad = SCNCylinder(radius: radius, height: 0.03)
            let padMat = SCNMaterial()
            padMat.lightingModel = .physicallyBased
            padMat.diffuse.contents = UIColor(red: 0.055, green: 0.058, blue: 0.068, alpha: 1.0)
            padMat.metalness.contents = 0.35
            padMat.roughness.contents = 0.18
            pad.firstMaterial = padMat

            let padNode = SCNNode(geometry: pad)
            padNode.position = SCNVector3(Float(slot.positionX), 0.015, Float(slot.positionZ))
            scene.rootNode.addChildNode(padNode)

            let ring = SCNTorus(ringRadius: radius, pipeRadius: isHero ? 0.024 : 0.016)
            let ringMat = SCNMaterial()
            ringMat.diffuse.contents = UIColor.white
            ringMat.emission.contents = isHero
                ? UIColor(red: 1.0, green: 0.22, blue: 0.20, alpha: 1.0)
                : UIColor(red: 0.72, green: 0.80, blue: 0.95, alpha: 1.0)
            ringMat.emission.intensity = isHero ? 1.35 : 0.65
            ring.firstMaterial = ringMat

            let ringNode = SCNNode(geometry: ring)
            ringNode.position = SCNVector3(Float(slot.positionX), 0.026, Float(slot.positionZ))
            scene.rootNode.addChildNode(ringNode)
        }
    }

    private static func addArchitecture(to scene: SCNScene) {
        let wallMaterial = SCNMaterial()
        wallMaterial.lightingModel = .physicallyBased
        wallMaterial.diffuse.contents = UIColor(red: 0.075, green: 0.08, blue: 0.095, alpha: 1.0)
        wallMaterial.roughness.contents = 0.64
        wallMaterial.metalness.contents = 0.14

        let pillarMaterial = SCNMaterial()
        pillarMaterial.lightingModel = .physicallyBased
        pillarMaterial.diffuse.contents = UIColor(red: 0.11, green: 0.115, blue: 0.135, alpha: 1.0)
        pillarMaterial.roughness.contents = 0.38
        pillarMaterial.metalness.contents = 0.52

        // Mur arrière
        let backWall = SCNBox(width: 28, height: 6.4, length: 0.4, chamferRadius: 0)
        backWall.firstMaterial = wallMaterial
        let backNode = SCNNode(geometry: backWall)
        backNode.position = SCNVector3(0, 3.2, -8.2)
        scene.rootNode.addChildNode(backNode)

        // Liseré lumineux horizontal mur arrière
        let accentStrip = SCNBox(width: 22, height: 0.05, length: 0.08, chamferRadius: 0.02)
        let accentMat = SCNMaterial()
        accentMat.diffuse.contents = UIColor.white
        accentMat.emission.contents = UIColor(red: 0.95, green: 0.25, blue: 0.22, alpha: 1.0)
        accentMat.emission.intensity = 1.4
        accentStrip.firstMaterial = accentMat
        let accentNode = SCNNode(geometry: accentStrip)
        accentNode.position = SCNVector3(0, 1.85, -7.96)
        scene.rootNode.addChildNode(accentNode)

        // Murs latéraux
        let sideWall = SCNBox(width: 0.4, height: 6.4, length: 24, chamferRadius: 0)
        sideWall.firstMaterial = wallMaterial
        let leftWall = SCNNode(geometry: sideWall)
        leftWall.position = SCNVector3(-13.8, 3.2, 3.2)
        scene.rootNode.addChildNode(leftWall)

        let rightWall = SCNNode(geometry: sideWall)
        rightWall.position = SCNVector3(13.8, 3.2, 3.2)
        scene.rootNode.addChildNode(rightWall)

        // Colonnes architecturales symétriques
        let pillar = SCNBox(width: 0.46, height: 6.2, length: 0.65, chamferRadius: 0.05)
        pillar.firstMaterial = pillarMaterial
        for zPos in [-5.5, -1.0, 3.5] as [Float] {
            for xPos in [-11.8, 11.8] as [Float] {
                let pNode = SCNNode(geometry: pillar)
                pNode.position = SCNVector3(xPos, 3.1, zPos)
                scene.rootNode.addChildNode(pNode)
            }
        }

        // Plafond sombre
        let ceiling = SCNBox(width: 28, height: 0.3, length: 24, chamferRadius: 0)
        let ceilingMat = SCNMaterial()
        ceilingMat.diffuse.contents = UIColor(red: 0.04, green: 0.042, blue: 0.05, alpha: 1.0)
        ceilingMat.roughness.contents = 0.85
        ceiling.firstMaterial = ceilingMat
        let ceilingNode = SCNNode(geometry: ceiling)
        ceilingNode.position = SCNVector3(0, 6.1, 3.2)
        scene.rootNode.addChildNode(ceilingNode)

        // Softboxes plafond alignés au-dessus des emplacements
        let stripMaterial = SCNMaterial()
        stripMaterial.diffuse.contents = UIColor.white
        stripMaterial.emission.contents = UIColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 1.0)
        stripMaterial.emission.intensity = 1.9

        for xOffset in [-4.8, 0.0, 4.8] as [Float] {
            let strip = SCNBox(width: 2.4, height: 0.06, length: 5.4, chamferRadius: 0.02)
            strip.firstMaterial = stripMaterial
            let stripNode = SCNNode(geometry: strip)
            stripNode.position = SCNVector3(xOffset, 5.4, -0.6)
            scene.rootNode.addChildNode(stripNode)
        }
    }

    private static func addLighting(to scene: SCNScene) {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 190
        ambient.color = UIColor(red: 0.82, green: 0.86, blue: 0.95, alpha: 1.0)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        // Spots principaux dédiés au-dessus de chaque emplacement
        for (index, slot) in GarageSlot.starterSlots.enumerated() {
            let spot = SCNLight()
            spot.type = .spot
            spot.intensity = index == 0 ? 1_150 : 860
            spot.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1.0)
            spot.spotInnerAngle = 24
            spot.spotOuterAngle = 64
            spot.castsShadow = index == 0
            spot.shadowRadius = 7
            spot.shadowColor = UIColor.black.withAlphaComponent(0.55)

            let spotNode = SCNNode()
            spotNode.light = spot
            spotNode.position = SCNVector3(
                Float(slot.positionX),
                5.3,
                Float(slot.positionZ) + 2.1
            )
            spotNode.look(at: SCNVector3(Float(slot.positionX), 0.5, Float(slot.positionZ)))
            scene.rootNode.addChildNode(spotNode)
        }

        // Lumière de contour froide pour découper la silhouette des carrosseries
        let rim = SCNLight()
        rim.type = .directional
        rim.intensity = 320
        rim.color = UIColor(red: 0.56, green: 0.74, blue: 1.0, alpha: 1.0)
        let rimNode = SCNNode()
        rimNode.light = rim
        rimNode.eulerAngles = SCNVector3(-Float.pi / 4, Float.pi / 3, 0)
        scene.rootNode.addChildNode(rimNode)
    }

    private static func makeEpoxyFloorTexture() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor(red: 0.068, green: 0.072, blue: 0.084, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            // Joints discrets de dalles showroom époxy
            UIColor(white: 1.0, alpha: 0.045).setStroke()
            ctx.cgContext.setLineWidth(1.5)
            ctx.cgContext.stroke(CGRect(x: 0.5, y: 0.5, width: 255, height: 255))
            ctx.cgContext.move(to: CGPoint(x: 128, y: 0))
            ctx.cgContext.addLine(to: CGPoint(x: 128, y: 256))
            ctx.cgContext.move(to: CGPoint(x: 0, y: 128))
            ctx.cgContext.addLine(to: CGPoint(x: 256, y: 128))
            ctx.cgContext.strokePath()
        }
    }
}
