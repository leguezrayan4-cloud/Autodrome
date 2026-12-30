import Combine
import Foundation
import SceneKit
import UIKit

/// Disponibilité réelle des interactions mécaniques sur le modèle USDZ actuellement chargé.
struct ShowroomInteractionAvailability: Equatable {
    var doorsAvailable: Bool = false
    var trunkAvailable: Bool = false
    var headlightsAvailable: Bool = false
    var wheelsAvailable: Bool = false
    var engineAudioAvailable: Bool = false
    var interiorViewAvailable: Bool = true
}

/// Contrôleur temps réel des interactions mécaniques et visuelles d'un véhicule
/// stationné dans le showroom 3D.
///
/// Ne simule jamais de fausses pièces mobiles : chaque action vérifie la présence
/// réelle des nœuds/matériaux résolus dans la hiérarchie USDZ chargée.
final class VehicleShowroomController: ObservableObject {
    @Published private(set) var availability = ShowroomInteractionAvailability()
    @Published private(set) var doorsOpen = false
    @Published private(set) var trunkOpen = false
    @Published private(set) var headlightsOn = false
    @Published private(set) var engineRunning = false
    @Published private(set) var isRevving = false
    @Published private(set) var wheelsSpinning = false
    @Published private(set) var currentRPM: Int = 0
    @Published private(set) var statusBanner: String?

    private weak var activeCarNode: SCNNode?
    private var activeSpec: VehicleSpec?
    private var resolvedParts = ResolvedVehicleParts()

    private var baseDoorEuler: [ObjectIdentifier: SCNVector3] = [:]
    private var baseTrunkEuler: [ObjectIdentifier: SCNVector3] = [:]
    private var baseCarPositionY: Float = 0

    private var rpmTimer: Timer?
    private var bannerWorkItem: DispatchWorkItem?

    private let vibrationKey = "showroomEngineVibration"
    private let wheelSpinKey = "showroomWheelSpin"
    private let headlightPrefix = "cinematicHeadlight"

    deinit {
        rpmTimer?.invalidate()
        bannerWorkItem?.cancel()
    }

    /// Associe le contrôleur au nœud 3D réel de la voiture active dans le showroom.
    func bind(carNode: SCNNode?, spec: VehicleSpec?) {
        resetAllInteractions(silent: true)
        activeCarNode = carNode
        activeSpec = spec
        baseDoorEuler.removeAll()
        baseTrunkEuler.removeAll()

        guard let node = carNode, let vehicleSpec = spec else {
            availability = ShowroomInteractionAvailability()
            return
        }

        baseCarPositionY = node.position.y
        resolvedParts = VehiclePartResolver.resolve(in: node)

        for door in resolvedParts.doorNodes {
            baseDoorEuler[ObjectIdentifier(door)] = door.eulerAngles
        }
        for trunk in resolvedParts.trunkNodes + resolvedParts.hoodNodes {
            baseTrunkEuler[ObjectIdentifier(trunk)] = trunk.eulerAngles
        }

        let hasSpotHeadlights = node.childNodes(passingTest: { child, _ in
            child.name?.hasPrefix(self.headlightPrefix) == true
        }).isEmpty == false

        availability = ShowroomInteractionAvailability(
            doorsAvailable: !resolvedParts.doorNodes.isEmpty,
            trunkAvailable: !(resolvedParts.trunkNodes.isEmpty && resolvedParts.hoodNodes.isEmpty),
            headlightsAvailable: hasSpotHeadlights || !resolvedParts.headlightNodes.isEmpty,
            wheelsAvailable: !resolvedParts.wheelNodes.isEmpty,
            engineAudioAvailable: !vehicleSpec.carDefinition.engineAudioResourceName.isEmpty,
            interiorViewAvailable: vehicleSpec.capabilities.supportsInteriorCamera
        )
    }

    func toggleDoors() {
        guard availability.doorsAvailable else {
            showBanner("Portes fusionnées dans ce modèle USDZ.")
            return
        }

        doorsOpen.toggle()
        ShowroomAudioEngine.shared.playMechanicalCue()

        for door in resolvedParts.doorNodes {
            let base = baseDoorEuler[ObjectIdentifier(door)] ?? door.eulerAngles
            let sideSign: Float = door.position.x < 0 ? -1.0 : 1.0
            let targetY = base.y + (doorsOpen ? sideSign * 0.92 : 0.0)
            let action = SCNAction.rotateTo(
                x: CGFloat(base.x),
                y: CGFloat(targetY),
                z: CGFloat(base.z),
                duration: 0.65,
                usesShortestUnitArc: true
            )
            action.timingMode = .easeInEaseOut
            door.runAction(action, forKey: "showroomDoorAction")
        }
        showBanner(doorsOpen ? "Portes ouvertes" : "Portes fermées")
    }

    func toggleTrunk() {
        let targets = resolvedParts.trunkNodes.isEmpty ? resolvedParts.hoodNodes : resolvedParts.trunkNodes
        guard !targets.isEmpty else {
            showBanner("Coffre / capot non séparé sur ce modèle USDZ.")
            return
        }

        trunkOpen.toggle()
        ShowroomAudioEngine.shared.playMechanicalCue()

        for node in targets {
            let base = baseTrunkEuler[ObjectIdentifier(node)] ?? node.eulerAngles
            let targetX = base.x + (trunkOpen ? -0.68 : 0.0)
            let action = SCNAction.rotateTo(
                x: CGFloat(targetX),
                y: CGFloat(base.y),
                z: CGFloat(base.z),
                duration: 0.6,
                usesShortestUnitArc: true
            )
            action.timingMode = .easeInEaseOut
            node.runAction(action, forKey: "showroomTrunkAction")
        }
        showBanner(trunkOpen ? "Coffre ouvert" : "Coffre fermé")
    }

    func toggleHeadlights() {
        guard let node = activeCarNode, availability.headlightsAvailable else {
            showBanner("Phares indisponibles sur ce modèle.")
            return
        }

        headlightsOn.toggle()
        ShowroomAudioEngine.shared.playMechanicalCue()

        let targetIntensity: CGFloat = headlightsOn ? 620 : 0
        node.enumerateChildNodes { child, _ in
            guard child.name?.hasPrefix(self.headlightPrefix) == true,
                  let light = child.light else {
                return
            }
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.25
            light.intensity = targetIntensity
            SCNTransaction.commit()
        }

        for headlight in resolvedParts.headlightNodes {
            for material in headlight.geometry?.materials ?? [] {
                material.emission.contents = UIColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1.0)
                material.emission.intensity = headlightsOn ? 2.4 : 0.0
            }
        }
        showBanner(headlightsOn ? "Phares allumés" : "Phares éteints")
    }

    func toggleEngine() {
        guard let spec = activeSpec else { return }

        if engineRunning {
            engineRunning = false
            isRevving = false
            currentRPM = 0
            stopRPMTimer()
            activeCarNode?.removeAction(forKey: vibrationKey)
            if let node = activeCarNode {
                node.position.y = baseCarPositionY
            }
            ShowroomAudioEngine.shared.stopEngine()
            setTaillightGlow(intensity: 0.0)
            showBanner("Moteur arrêté")
        } else {
            engineRunning = true
            let idle = idleRPM(for: spec)
            currentRPM = idle
            ShowroomAudioEngine.shared.startEngine(resourceName: spec.carDefinition.engineAudioResourceName)
            startEngineVibration()
            startRPMTimer()
            setTaillightGlow(intensity: 0.9)
            showBanner("Moteur démarré — ralenti \(idle) tr/min")
        }
    }

    func setRevving(_ revving: Bool) {
        guard engineRunning else {
            if revving {
                showBanner("Démarrez d'abord le moteur.")
            }
            return
        }
        isRevving = revving
    }

    func toggleWheelSpin() {
        guard availability.wheelsAvailable else {
            showBanner("Roues fusionnées avec la carrosserie sur ce modèle USDZ.")
            return
        }

        wheelsSpinning.toggle()
        ShowroomAudioEngine.shared.playMechanicalCue()

        for wheel in resolvedParts.wheelNodes {
            wheel.removeAction(forKey: wheelSpinKey)
            if wheelsSpinning {
                let spin = SCNAction.repeatForever(SCNAction.rotateBy(x: .pi * 2, y: 0, z: 0, duration: 1.15))
                wheel.runAction(spin, forKey: wheelSpinKey)
            }
        }
        showBanner(wheelsSpinning ? "Rotation des roues active" : "Roues arrêtées")
    }

    func resetAllInteractions(silent: Bool = false) {
        stopRPMTimer()
        ShowroomAudioEngine.shared.stopEngine()

        if let node = activeCarNode {
            node.removeAction(forKey: vibrationKey)
            node.position.y = baseCarPositionY
            node.enumerateChildNodes { child, _ in
                if child.name?.hasPrefix(self.headlightPrefix) == true {
                    child.light?.intensity = 0
                }
            }
        }

        for door in resolvedParts.doorNodes {
            door.removeAction(forKey: "showroomDoorAction")
            if let base = baseDoorEuler[ObjectIdentifier(door)] {
                door.eulerAngles = base
            }
        }

        for trunk in resolvedParts.trunkNodes + resolvedParts.hoodNodes {
            trunk.removeAction(forKey: "showroomTrunkAction")
            if let base = baseTrunkEuler[ObjectIdentifier(trunk)] {
                trunk.eulerAngles = base
            }
        }

        for wheel in resolvedParts.wheelNodes {
            wheel.removeAction(forKey: wheelSpinKey)
        }

        setTaillightGlow(intensity: 0.0)

        doorsOpen = false
        trunkOpen = false
        headlightsOn = false
        engineRunning = false
        isRevving = false
        wheelsSpinning = false
        currentRPM = 0

        if !silent {
            showBanner("Interactions réinitialisées")
        }
    }

    private func idleRPM(for spec: VehicleSpec) -> Int {
        switch spec.id {
        case "lexus-lfa": return 950
        case "mclaren-solus-gt": return 1_250
        default: return 780
        }
    }

    private func redlineRPM(for spec: VehicleSpec) -> Int {
        switch spec.id {
        case "lexus-lfa": return 9_000
        case "mclaren-solus-gt": return 10_000
        default: return 6_600
        }
    }

    private func startRPMTimer() {
        stopRPMTimer()
        rpmTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self, let spec = self.activeSpec, self.engineRunning else { return }
            let idle = Double(self.idleRPM(for: spec))
            let redline = Double(self.redlineRPM(for: spec))
            let target = self.isRevving ? redline * 0.94 : idle
            let speed = self.isRevving ? 0.14 : 0.09
            let next = Double(self.currentRPM) + (target - Double(self.currentRPM)) * speed
            self.currentRPM = Int(next.rounded())

            let normalized = (next - idle) / max(redline - idle, 1.0)
            ShowroomAudioEngine.shared.updateEngineRPM(normalized: normalized)
            if self.isRevving {
                self.setTaillightGlow(intensity: 0.9 + CGFloat(normalized) * 1.4)
            }
        }
    }

    private func stopRPMTimer() {
        rpmTimer?.invalidate()
        rpmTimer = nil
    }

    private func startEngineVibration() {
        guard let node = activeCarNode else { return }
        node.removeAction(forKey: vibrationKey)
        let baseY = baseCarPositionY
        let vib = SCNAction.repeatForever(
            SCNAction.sequence([
                SCNAction.move(to: SCNVector3(node.position.x, baseY + 0.0022, node.position.z), duration: 0.045),
                SCNAction.move(to: SCNVector3(node.position.x, baseY - 0.0018, node.position.z), duration: 0.045)
            ])
        )
        node.runAction(vib, forKey: vibrationKey)
    }

    private func setTaillightGlow(intensity: CGFloat) {
        for tail in resolvedParts.taillightNodes {
            for material in tail.geometry?.materials ?? [] {
                material.emission.contents = UIColor(red: 1.0, green: 0.08, blue: 0.08, alpha: 1.0)
                material.emission.intensity = intensity
            }
        }
    }

    private func showBanner(_ text: String) {
        bannerWorkItem?.cancel()
        statusBanner = text
        let work = DispatchWorkItem { [weak self] in
            if self?.statusBanner == text {
                self?.statusBanner = nil
            }
        }
        bannerWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }
}
