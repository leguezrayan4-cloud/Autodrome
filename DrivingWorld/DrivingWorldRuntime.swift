import SceneKit

struct DrivingControls: Equatable {
    var throttle = false
    var brake = false
    var steering: Float = 0
}

final class DrivingWorldRuntime: NSObject, SCNSceneRendererDelegate {
    enum RuntimeError: LocalizedError {
        case invalidVehicleModel(String)
        case missingChassisBody

        var errorDescription: String? {
            switch self {
            case .invalidVehicleModel(let name):
                return "Impossible de préparer le modèle \(name) pour la conduite."
            case .missingChassisBody:
                return "Le véhicule ne possède pas de corps physique exploitable."
            }
        }
    }

    private let saveStore: DrivingSaveStore
    private let vehicleID: String
    private let onSaveError: (String) -> Void
    private let chassis: SCNNode
    private let vehicle: SCNPhysicsVehicle
    private let cameraNode: SCNNode
    private let inputLock = NSLock()
    private let persistenceLock = NSLock()
    private var controls = DrivingControls()
    private var lastSaveTime: TimeInterval = 0
    private var hasReportedSaveError = false

    let scene: SCNScene

    init(
        definition: CarDefinition,
        saveStore: DrivingSaveStore = DrivingSaveStore(),
        onSaveError: @escaping (String) -> Void
    ) throws {
        self.saveStore = saveStore
        vehicleID = definition.id
        self.onSaveError = onSaveError

        let scene = DrivingWorldSceneBuilder.buildScene()
        self.scene = scene
        cameraNode = DrivingWorldSceneBuilder.makeCamera(in: scene)

        let initialTransform = try saveStore.load(vehicleID: definition.id)
            ?? DrivingWorldSceneBuilder.initialTransform(for: definition)

        let chassisGeometry = SCNBox(width: 2, height: 0.58, length: 4.3, chamferRadius: 0.12)
        let chassisShape = SCNPhysicsShape(geometry: chassisGeometry, options: nil)
        let chassis = SCNNode()
        chassis.name = "playerVehicle-\(definition.id)"
        chassis.position = initialTransform.scenePosition
        chassis.eulerAngles.y = initialTransform.sceneYaw
        chassis.physicsBody = SCNPhysicsBody(type: .dynamic, shape: chassisShape)
        chassis.physicsBody?.mass = 1_450
        chassis.physicsBody?.friction = 0.85
        chassis.physicsBody?.rollingFriction = 0.02
        chassis.physicsBody?.restitution = 0
        chassis.physicsBody?.damping = 0.08
        chassis.physicsBody?.angularDamping = 0.82
        chassis.physicsBody?.allowsResting = false

        let model = try CarFactory.makeCar(for: definition)
        guard !model.childNodes.isEmpty else {
            throw RuntimeError.invalidVehicleModel(definition.displayName)
        }
        model.position.y = -0.48
        chassis.addChildNode(model)
        scene.rootNode.addChildNode(chassis)
        guard let chassisBody = chassis.physicsBody else {
            throw RuntimeError.missingChassisBody
        }

        let wheels = (0..<4).map { index -> SCNPhysicsVehicleWheel in
            let front = index < 2
            let side: Float = index.isMultiple(of: 2) ? -1 : 1
            let wheelNode = SCNNode()
            wheelNode.name = "physicsWheel-\(index)"
            chassis.addChildNode(wheelNode)
            let wheel = SCNPhysicsVehicleWheel(node: wheelNode)
            wheel.connectionPosition = SCNVector3(
                side * 0.72,
                -0.16,
                front ? 1.28 : -1.24
            )
            wheel.isFrontWheel = front
            wheel.radius = 0.36
            wheel.suspensionStiffness = 55
            wheel.suspensionCompression = 4.4
            wheel.suspensionDamping = 5.2
            wheel.maximumSuspensionTravel = 0.28
            wheel.frictionSlip = 1.65
            wheel.maximumSuspensionForce = 10_000
            return wheel
        }
        vehicle = SCNPhysicsVehicle(chassisBody: chassisBody, wheels: wheels)
        scene.physicsWorld.addBehavior(vehicle)
        self.chassis = chassis
        super.init()
    }

    func setControls(_ controls: DrivingControls) {
        inputLock.lock()
        self.controls = controls
        inputLock.unlock()
    }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        inputLock.lock()
        let currentControls = controls
        inputLock.unlock()

        let steeringAngle = CGFloat(currentControls.steering * 0.42)
        vehicle.setSteeringAngle(steeringAngle, forWheelAt: 0)
        vehicle.setSteeringAngle(steeringAngle, forWheelAt: 1)

        let engineForce: CGFloat = currentControls.throttle && !currentControls.brake ? 3_600 : 0
        let brakingForce: CGFloat = currentControls.brake ? 3_200 : 0
        for wheelIndex in 0..<4 {
            vehicle.applyBrakingForce(brakingForce, forWheelAt: wheelIndex)
        }
        vehicle.applyEngineForce(engineForce, forWheelAt: 2)
        vehicle.applyEngineForce(engineForce, forWheelAt: 3)

        updateCamera()

        if time - lastSaveTime >= 2.0 {
            lastSaveTime = time
            saveCurrentTransform()
        }
    }

    func saveCurrentTransform() {
        persistenceLock.lock()
        defer { persistenceLock.unlock() }
        let transform = SavedVehicleTransform(
            position: chassis.presentation.position,
            yaw: chassis.presentation.eulerAngles.y
        )
        do {
            try saveStore.save(vehicleID: vehicleID, transform: transform)
            hasReportedSaveError = false
        } catch {
            guard !hasReportedSaveError else { return }
            hasReportedSaveError = true
            DispatchQueue.main.async { [onSaveError] in
                onSaveError(error.localizedDescription)
            }
        }
    }

    private func updateCamera() {
        let carTransform = chassis.presentation
        let position = carTransform.position
        let yaw = carTransform.eulerAngles.y
        let forwardX = sin(yaw)
        let forwardZ = cos(yaw)
        let targetPosition = SCNVector3(
            position.x - forwardX * 8.5,
            position.y + 3.2,
            position.z - forwardZ * 8.5
        )
        let cameraPosition = cameraNode.position
        cameraNode.position = SCNVector3(
            cameraPosition.x + (targetPosition.x - cameraPosition.x) * 0.09,
            cameraPosition.y + (targetPosition.y - cameraPosition.y) * 0.09,
            cameraPosition.z + (targetPosition.z - cameraPosition.z) * 0.09
        )
        cameraNode.look(at: SCNVector3(position.x, position.y + 0.7, position.z))
    }
}
