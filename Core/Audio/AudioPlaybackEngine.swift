import AVFoundation
import Foundation
import QuartzCore

@MainActor
public final class AudioPlaybackEngine {
    private struct PlayerSlot {
        let player: AVAudioPlayerNode
        var queuedUntil: TimeInterval = 0
    }

    private(set) var engine: AVAudioEngine?
    private let poolSize: Int
    private var configurationObserver: NSObjectProtocol?
    private var idleTask: Task<Void, Never>?
    private var lastPlay: TimeInterval = 0
    private var retryAfter: TimeInterval = 0
    var onFailureChanged: ((Bool) -> Void)?
    private(set) var failed = false {
        didSet { if oldValue != failed { onFailureChanged?(failed) } }
    }
    var startEngine: (AVAudioEngine) throws -> Void = { try $0.start() }
    private let classifier = KeyClassifier()
    private let fallbackPack = SoundPack(
        id: "fallback",
        name: "Fallback",
        summary: "Fallback preset.",
        gain: 1.0,
        pitchJitterRange: 0...0,
        sampleGroups: [:]
    )
    private var playerSlots: [PlayerSlot] = []
    private var packIndex: [String: SoundPack] = [:]
    private var currentPack: SoundPack
    private var masterVolume: Double = 0.72

    public init(packs: [SoundPack] = SoundPackLibrary.all, poolSize: Int = 14) {
        currentPack = packs.first ?? fallbackPack
        packIndex = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })

        self.poolSize = max(1, poolSize)
        activatePack(id: currentPack.id)
    }

    public var availablePacks: [SoundPack] {
        packIndex.values.sorted { lhs, rhs in
            if lhs.isBuiltIn != rhs.isBuiltIn {
                return lhs.isBuiltIn
            }

            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    public func replacePacks(_ packs: [SoundPack], selecting preferredID: String? = nil) {
        packIndex = Dictionary(uniqueKeysWithValues: packs.map { ($0.id, $0) })
        let targetID = preferredID ?? currentPack.id
        currentPack = packIndex[targetID] ?? packs.first ?? fallbackPack
        ClackinatorLogger.audio.info("Available sound packs updated: \(self.packIndex.count, privacy: .public)")
    }

    public func activatePack(id: String) {
        if let pack = packIndex[id] {
            currentPack = pack
            ClackinatorLogger.audio.info("Activated sound pack: \(pack.name, privacy: .private)")
        }
    }

    public func setMasterVolume(_ volume: Double) {
        masterVolume = max(0, min(1, volume))
    }

    @discardableResult
    public func play(_ keyEvent: KeyEvent) -> Bool {
        guard masterVolume > 0 else { return false }
        let keyClass = classifier.classify(keyEvent)
        guard let buffer = currentPack.randomBuffer(for: keyClass, phase: keyEvent.phase) else {
            failed = true
            return false
        }
        guard ensureRunning(), let slot = nextSlot(isRepeat: keyEvent.isRepeat),
              engine?.isRunning == true else { return false }

        let now = CACurrentMediaTime()
        let player = playerSlots[slot].player
        if playerSlots[slot].queuedUntil > now {
            player.stop()
        }
        playerSlots[slot].queuedUntil = now + buffer.durationSeconds
        player.volume = Float(masterVolume) * currentPack.gain * (keyEvent.isRepeat ? 0.55 : 1)
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying { player.play() }
        lastPlay = now
        scheduleIdleCheck()
        return true
    }

    public func reset() {
        idleTask?.cancel()
        idleTask = nil
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        engine?.stop()
        playerSlots.removeAll()
        engine = nil
        retryAfter = 0
        failed = false
    }

    deinit {
        idleTask?.cancel()
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
    }

    private func scheduleIdleCheck() {
        guard idleTask == nil else { return }
        idleTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self else { return }
                if CACurrentMediaTime() - lastPlay >= 15 {
                    reset()
                    return
                }
            }
        }
    }

    private func ensureRunning() -> Bool {
        if engine?.isRunning == true { return true }
        guard CACurrentMediaTime() >= retryAfter else { return false }
        reset()
        let graph = AVAudioEngine()
        let output = graph.outputNode.outputFormat(forBus: 0)
        guard output.channelCount > 0, output.sampleRate > 0 else { return startFailed() }
        let mixer = graph.mainMixerNode
        for _ in 0..<poolSize {
            let player = AVAudioPlayerNode()
            graph.attach(player)
            graph.connect(player, to: mixer, format: SoundSynthesizer.format)
            playerSlots.append(PlayerSlot(player: player))
        }

        engine = graph
        let resetCurrentGraph: @MainActor @Sendable () -> Void = { [weak self, weak graph] in
            guard let self, let graph, self.engine === graph else { return }
            self.reset()
        }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: graph, queue: nil
        ) { _ in
            Task { @MainActor in resetCurrentGraph() }
        }
        do {
            try startEngine(graph)
            guard graph.isRunning else { return startFailed() }
            return true
        } catch {
            return startFailed()
        }
    }

    private func startFailed() -> Bool {
        reset()
        failed = true
        retryAfter = CACurrentMediaTime() + 1
        ClackinatorLogger.audio.error("Audio output unavailable. Will retry on demand.")
        return false
    }

    private func nextSlot(isRepeat: Bool) -> Int? {
        let now = CACurrentMediaTime()

        if let freeIndex = playerSlots.firstIndex(where: { $0.queuedUntil <= now }) {
            return freeIndex
        }

        if isRepeat {
            return nil
        }

        return playerSlots.enumerated().min(by: { $0.element.queuedUntil < $1.element.queuedUntil })?.offset
    }
}

private extension AVAudioPCMBuffer {
    var durationSeconds: TimeInterval {
        guard format.sampleRate > 0 else {
            return 0
        }

        return Double(frameLength) / format.sampleRate
    }
}
