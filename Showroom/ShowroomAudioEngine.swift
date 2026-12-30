import AVFoundation
import Foundation

/// Moteur audio temps réel du showroom AUTODROME.
///
/// Exploite les fichiers WAV présents dans `Resources/Audio/` (ambiance showroom,
/// signaux mécaniques et sons moteur spécifiques à chaque véhicule).
/// Dégrade silencieusement si un fichier est absent ou si la session audio est indisponible.
final class ShowroomAudioEngine {
    static let shared = ShowroomAudioEngine()

    private let audioEngine = AVAudioEngine()
    private let enginePlayer = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let ambiencePlayer = AVAudioPlayerNode()
    private let cuePlayer = AVAudioPlayerNode()

    private var engineBuffer: AVAudioPCMBuffer?
    private var ambienceBuffer: AVAudioPCMBuffer?
    private var mechanicalCueBuffer: AVAudioPCMBuffer?
    private var cameraWhooshBuffer: AVAudioPCMBuffer?

    private var currentEngineResource: String?
    private var isEngineRunning = false
    private var isConfigured = false

    private init() {}

    func prepareIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true

        configureAudioSession()

        audioEngine.attach(enginePlayer)
        audioEngine.attach(timePitch)
        audioEngine.attach(ambiencePlayer)
        audioEngine.attach(cuePlayer)

        let mainMixer = audioEngine.mainMixerNode
        audioEngine.connect(enginePlayer, to: timePitch, format: nil)
        audioEngine.connect(timePitch, to: mainMixer, format: nil)
        audioEngine.connect(ambiencePlayer, to: mainMixer, format: nil)
        audioEngine.connect(cuePlayer, to: mainMixer, format: nil)

        ambiencePlayer.volume = 0.22
        enginePlayer.volume = 0.0
        cuePlayer.volume = 0.45
        timePitch.pitch = 0
        timePitch.rate = 1.0

        ambienceBuffer = loadBuffer(named: "showroom_ambience")
        mechanicalCueBuffer = loadBuffer(named: "mechanical_cues")
        cameraWhooshBuffer = loadBuffer(named: "camera_orbit_whooshes")

        do {
            try audioEngine.start()
        } catch {
            // Audio optionnel : ne jamais bloquer le rendu 3D si AVAudioEngine échoue.
        }
    }

    func startAmbience() {
        prepareIfNeeded()
        guard let buffer = ambienceBuffer, !ambiencePlayer.isPlaying else { return }
        ensureEngineRunning()
        ambiencePlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        ambiencePlayer.play()
    }

    func stopAmbience() {
        ambiencePlayer.stop()
    }

    func startEngine(resourceName: String) {
        prepareIfNeeded()
        ensureEngineRunning()

        if currentEngineResource != resourceName || engineBuffer == nil {
            engineBuffer = loadBuffer(named: resourceName)
            currentEngineResource = resourceName
        }

        guard let buffer = engineBuffer else {
            isEngineRunning = true
            return
        }

        enginePlayer.stop()
        timePitch.pitch = -350
        timePitch.rate = 0.85
        enginePlayer.volume = 0.65
        enginePlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        enginePlayer.play()
        isEngineRunning = true
    }

    func stopEngine() {
        enginePlayer.stop()
        enginePlayer.volume = 0.0
        timePitch.pitch = 0
        timePitch.rate = 1.0
        isEngineRunning = false
    }

    /// Met à jour la hauteur/vitesse du son moteur selon le régime normalisé [0...1].
    func updateEngineRPM(normalized: Double) {
        guard isEngineRunning else { return }
        let clamped = min(max(normalized, 0.0), 1.0)
        // Plage réaliste : ralenti sourd (-350 cents) jusqu'à zone rouge (+950 cents).
        timePitch.pitch = Float(-350.0 + clamped * 1300.0)
        timePitch.rate = Float(0.85 + clamped * 0.72)
        enginePlayer.volume = Float(0.55 + clamped * 0.35)
    }

    func playMechanicalCue() {
        prepareIfNeeded()
        guard let buffer = mechanicalCueBuffer else { return }
        ensureEngineRunning()
        cuePlayer.stop()
        cuePlayer.scheduleBuffer(buffer, at: nil, options: [])
        cuePlayer.play()
    }

    func playCameraWhoosh() {
        prepareIfNeeded()
        guard let buffer = cameraWhooshBuffer else { return }
        ensureEngineRunning()
        cuePlayer.stop()
        cuePlayer.scheduleBuffer(buffer, at: nil, options: [])
        cuePlayer.play()
    }

    func stopAll() {
        stopEngine()
        stopAmbience()
        cuePlayer.stop()
    }

    private func ensureEngineRunning() {
        if !audioEngine.isRunning {
            try? audioEngine.start()
        }
    }

    private func configureAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        #endif
    }

    private func loadBuffer(named name: String) -> AVAudioPCMBuffer? {
        let url = Bundle.main.url(forResource: name, withExtension: "wav")
            ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Resources/Audio")
        guard let fileURL = url else { return nil }

        do {
            let file = try AVAudioFile(forReading: fileURL)
            let frameCount = AVAudioFrameCount(file.length)
            guard frameCount > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else {
                return nil
            }
            try file.read(into: buffer)
            return buffer
        } catch {
            return nil
        }
    }
}
