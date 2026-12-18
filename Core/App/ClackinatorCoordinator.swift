import AppKit
import Foundation
import QuartzCore
import UniformTypeIdentifiers

@MainActor
public final class ClackinatorCoordinator: ObservableObject {
    private enum DefaultsKey {
        static let isEnabled = "isEnabled"
        static let selectedSoundPackID = "selectedSoundPackID"
        static let masterVolume = "masterVolume"
        static let launchAtLoginEnabled = "launchAtLoginEnabled"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
        static let hasRequestedKeyboardPermission = "hasRequestedKeyboardPermission"
    }

    public let channel: AppChannel
    public let canRequestAccess = !ClackinatorLifecycle.isPreview && KeyboardPermissionManager.hasTeamSignature
    @Published public private(set) var settingsOpenFailed = false
    private enum BackgroundPlayback { case waiting, muted, failed, scheduled }
    @Published private var backgroundPlayback: BackgroundPlayback = .waiting
    public var receivedBackgroundInput: Bool { backgroundPlayback != .waiting }
    var appIsActive = { NSApp?.isActive ?? false }

    public var copyDescription: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let label = canRequestAccess ? channel.displayName : "Local development preview"
        return "\(label) · Build \(version)"
    }

    public var permissionGuidance: String {
        if settingsOpenFailed {
            return "Open System Settings manually → Privacy & Security → Input Monitoring. Enable this copy of Clackinator."
        }
        if !canRequestAccess {
            return "This is a test copy. Quit it and open the signed app in Applications before granting access."
        }
        return permissionStatus.summary
    }

    @Published public var isEnabled: Bool {
        didSet {
            guard hasLoadedSettings else { return }
            if oldValue != isEnabled {
                reconnect()
            }
            defaults.set(isEnabled, forKey: DefaultsKey.isEnabled)
            ClackinatorLogger.app.info("Typing sounds enabled: \(self.isEnabled, privacy: .public)")
        }
    }

    @Published public var selectedSoundPackID: String {
        didSet {
            guard hasLoadedSettings else { return }
            defaults.set(selectedSoundPackID, forKey: DefaultsKey.selectedSoundPackID)
            audioEngine.activatePack(id: selectedSoundPackID)
        }
    }

    @Published public var masterVolume: Double {
        didSet {
            guard hasLoadedSettings else { return }
            defaults.set(masterVolume, forKey: DefaultsKey.masterVolume)
            audioEngine.setMasterVolume(masterVolume)
        }
    }

    @Published public var launchAtLoginEnabled: Bool {
        didSet {
            guard hasLoadedSettings else { return }
            defaults.set(launchAtLoginEnabled, forKey: DefaultsKey.launchAtLoginEnabled)
            syncLaunchAtLogin()
        }
    }

    @Published public var hasCompletedOnboarding: Bool {
        didSet {
            guard hasLoadedSettings else { return }
            defaults.set(hasCompletedOnboarding, forKey: DefaultsKey.hasCompletedOnboarding)
        }
    }

    @Published public private(set) var permissionStatus: KeyboardPermissionStatus = .unknown
    @Published public private(set) var activeBackend: KeyboardCaptureBackend = .eventMonitor
    @Published public private(set) var launchAtLoginError: String?
    @Published public private(set) var soundPackErrorMessage: String?

    public var availableSoundPacks: [SoundPack] {
        soundPackCatalog.availablePacks
    }

    public var builtInSoundPacks: [SoundPack] {
        soundPackCatalog.availableBuiltInPacks
    }

    public var customSoundPacks: [SoundPack] {
        soundPackCatalog.availableCustomPacks
    }

    public var selectedSoundPack: SoundPack? {
        soundPackCatalog.pack(id: selectedSoundPackID)
    }

    public var menuBarSymbolName: String {
        if !isEnabled {
            return "keyboard"
        }

        switch permissionStatus {
        case .granted:
            return "keyboard.fill"
        case .unknown, .denied:
            return "keyboard.badge.ellipsis"
        }
    }

    public var backendSummary: String {
        "\(activeBackend.title) on \(channel.displayName)"
    }

    public var statusSummary: String {
        if !isEnabled { return "Typing sounds are off." }
        let input = receivedBackgroundInput ? "Background input received. " : ""
        if masterVolume == 0 { return input + "Volume is muted." }
        if audioUnavailable { return input + "Audio unavailable. Check your output and try Preview." }
        if inputUnavailable { return "Keyboard listener unavailable. Try Reconnect." }
        switch permissionStatus {
        case .granted:
            switch backgroundPlayback {
            case .waiting:
                return "Access allowed. Press a key in another app to check the connection."
            case .muted:
                return input + "Try another key now that volume is on."
            case .failed:
                return input + "Playback failed. Try another key or Reconnect."
            case .scheduled:
                return input + "Sound scheduled. Check your output if silent."
            }
        case .unknown:
            return "Allow Input Monitoring to play sounds in other apps."
        case .denied:
            return "Local only. Enable Input Monitoring for this copy of Clackinator."
        }
    }

    private let defaults: UserDefaults
    private let audioEngine: AudioPlaybackEngine
    private let soundPackCatalog: SoundPackCatalog
    private let permissionManager: any KeyboardPermissionManaging
    private let launchAtLoginManager: any LaunchAtLoginManaging
    private var keyboardEventSource: (any KeyboardEventSource)?
    private var settingsWindowController: SettingsWindowController?
    @Published public private(set) var audioUnavailable = false
    @Published public private(set) var inputUnavailable = false
    private var running = false
    private var healthTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    var makeSource = KeyboardEventSourceFactory.make
    private var hasLoadedSettings = false

    public init(
        channel: AppChannel,
        defaults: UserDefaults = .standard,
        audioEngine providedAudioEngine: AudioPlaybackEngine? = nil,
        soundPackCatalog providedSoundPackCatalog: SoundPackCatalog? = nil,
        permissionManager: (any KeyboardPermissionManaging)? = nil,
        launchAtLoginManager: (any LaunchAtLoginManaging)? = nil
    ) {
        let resolvedSoundPackCatalog = providedSoundPackCatalog ?? SoundPackCatalog()
        let resolvedAudioEngine = providedAudioEngine ?? AudioPlaybackEngine(packs: resolvedSoundPackCatalog.availablePacks)
        let resolvedPermissionManager = permissionManager ?? KeyboardPermissionManager.shared
        let resolvedLaunchAtLoginManager = launchAtLoginManager ?? LaunchAtLoginManager.shared

        self.channel = channel
        self.defaults = defaults
        self.audioEngine = resolvedAudioEngine
        self.soundPackCatalog = resolvedSoundPackCatalog
        self.permissionManager = resolvedPermissionManager
        self.launchAtLoginManager = resolvedLaunchAtLoginManager

        let savedSoundPackID = defaults.string(forKey: DefaultsKey.selectedSoundPackID)
            ?? resolvedSoundPackCatalog.availablePacks.first?.id
            ?? "linear"
        let savedVolume = defaults.object(forKey: DefaultsKey.masterVolume) as? Double ?? 0.74
        let savedEnabled = defaults.object(forKey: DefaultsKey.isEnabled) as? Bool ?? true
        let actualLaunchAtLogin = resolvedLaunchAtLoginManager.isEnabled()

        isEnabled = savedEnabled
        selectedSoundPackID = savedSoundPackID
        masterVolume = savedVolume.isFinite ? max(0, min(1, savedVolume)) : 0.74
        launchAtLoginEnabled = actualLaunchAtLogin
        hasCompletedOnboarding = defaults.object(forKey: DefaultsKey.hasCompletedOnboarding) as? Bool ?? false

        hasLoadedSettings = true
        _ = reloadSoundPacks(preferredSelection: savedSoundPackID)
        resolvedAudioEngine.onFailureChanged = { [weak self] failed in self?.audioUnavailable = failed }
        resolvedAudioEngine.setMasterVolume(masterVolume)
        refreshPermissionStatus()
    }

    public func start() {
        guard !running else { return }
        running = true
        reconnect()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.reconnect() }
            }
        }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.running, self.isEnabled else { return }
                self.refreshPermissionStatus()
            }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        healthTimer = timer

        if !hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                if self?.running == true { self?.presentSettings() }
            }
        }
    }

    public func refreshPermissionStatus() {
        let requested = defaults.bool(forKey: DefaultsKey.hasRequestedKeyboardPermission)
        let status: KeyboardPermissionStatus = !ClackinatorLifecycle.isPreview && permissionManager.preflight() ? .granted : (requested ? .denied : .unknown)
        let changed = permissionStatus != status
        if changed {
            permissionStatus = status
            settingsOpenFailed = false
        }
        let tapStopped = (keyboardEventSource as? EventTapKeyboardEventSource)?.isHealthy == false
        if running && isEnabled && (changed || keyboardEventSource == nil || tapStopped || inputUnavailable) {
            restartKeyboardEventSource()
        }
    }

    public func reconnect() {
        backgroundPlayback = .waiting
        keyboardEventSource?.stop()
        keyboardEventSource = nil
        inputUnavailable = false
        audioEngine.reset()
        refreshPermissionStatus()
    }

    public func requestKeyboardAccess() {
        guard !ClackinatorLifecycle.isPreview else { return }
        if !permissionManager.preflight() {
            defaults.set(true, forKey: DefaultsKey.hasRequestedKeyboardPermission)
            permissionManager.requestAccess()
        }
        reconnect()
        if permissionStatus != .granted {
            openPrivacySettings()
        }
    }

    public func openPrivacySettings() {
        guard !ClackinatorLifecycle.isPreview else { return }
        settingsOpenFailed = !permissionManager.openSystemSettings()
    }

    public func importCustomSoundPack() {
        let panel = NSOpenPanel()
        panel.title = "Import Keyboard Audio"
        panel.message = "Choose one MP3, M4A, WAV, or AIFF file to slice into a custom sound pack."
        panel.allowedContentTypes = [.mp3, .mpeg4Audio, .wav, .aiff]
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.resolvesAliases = true

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK, let sourceURL = panel.url else { return }

            Task { @MainActor [weak self] in
                self?.finishImport(from: sourceURL)
            }
        }
    }

    public func deleteCustomSoundPack(id: String) {
        do {
            try soundPackCatalog.deletePack(id: id)
            let preferredSelection = selectedSoundPackID == id ? builtInSoundPacks.first?.id : selectedSoundPackID
            _ = reloadSoundPacks(preferredSelection: preferredSelection)
            soundPackErrorMessage = nil
        } catch {
            soundPackErrorMessage = error.localizedDescription
            ClackinatorLogger.audio.error("Failed to delete custom sound pack \(id, privacy: .public): \(error.localizedDescription, privacy: .private)")
        }
    }

    public func previewSelectedSoundPack() {
        guard isEnabled else { return }

        let timestamp = CACurrentMediaTime()
        let press = KeyEvent(keyCode: 36, phase: .down, isRepeat: false, modifiers: [], timestamp: timestamp)
        let release = KeyEvent(keyCode: 36, phase: .up, isRepeat: false, modifiers: [], timestamp: timestamp + 0.045)

        audioEngine.play(press)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { [weak self] in
            guard let self, self.running, self.isEnabled else { return }
            self.audioEngine.play(release)
        }
    }

    public func presentSettings(activating: Bool = true) {
        if settingsWindowController == nil {
            let controller = SettingsWindowController(coordinator: self)
            controller.onClose = { [weak self] in
                self?.settingsWindowController = nil
            }
            settingsWindowController = controller
        }

        settingsWindowController?.present(activating: activating)
    }

    public func finishOnboarding() {
        hasCompletedOnboarding = true
        NSApp.keyWindow?.close()
    }

    public func shutdown() {
        running = false
        backgroundPlayback = .waiting
        healthTimer?.invalidate()
        healthTimer = nil
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
        audioEngine.reset()
        keyboardEventSource?.stop()
        keyboardEventSource = nil
    }

    @discardableResult
    private func reloadSoundPacks(preferredSelection: String? = nil) -> String {
        let packs = soundPackCatalog.availablePacks
        let resolvedSelection = packs.first(where: { $0.id == (preferredSelection ?? selectedSoundPackID) })?.id
            ?? builtInSoundPacks.first?.id
            ?? packs.first?.id
            ?? "linear"

        audioEngine.replacePacks(packs, selecting: resolvedSelection)

        if selectedSoundPackID != resolvedSelection {
            selectedSoundPackID = resolvedSelection
        } else {
            audioEngine.activatePack(id: resolvedSelection)
        }

        return resolvedSelection
    }

    private func finishImport(from sourceURL: URL) {
        do {
            let pack = try soundPackCatalog.importPack(from: sourceURL)
            _ = reloadSoundPacks(preferredSelection: pack.id)
            soundPackErrorMessage = nil
        } catch {
            soundPackErrorMessage = error.localizedDescription
            ClackinatorLogger.audio.error("Failed to import custom sound pack: \(error.localizedDescription, privacy: .private)")
        }
    }

    private func restartKeyboardEventSource() {
        backgroundPlayback = .waiting
        keyboardEventSource?.stop()
        keyboardEventSource = makeSource(channel, permissionStatus) { [weak self] keyEvent in
            self?.handleKeyEvent(keyEvent)
        }

        if let monitor = keyboardEventSource as? MonitorKeyboardEventSource {
            inputUnavailable = !monitor.hasLocalMonitor || (permissionStatus == .granted && !monitor.hasGlobalMonitor)
        } else {
            inputUnavailable = false
        }
        activeBackend = keyboardEventSource?.backend ?? .eventMonitor
        ClackinatorLogger.input.info("Keyboard backend active: \(self.activeBackend.rawValue, privacy: .public)")
    }

    private func handleKeyEvent(_ keyEvent: KeyEvent) {
        guard running, isEnabled else {
            return
        }

        let scheduled = audioEngine.play(keyEvent)
        guard permissionStatus == .granted, !appIsActive() else { return }
        let result: BackgroundPlayback
        if masterVolume == 0 {
            result = .muted
        } else if scheduled {
            result = .scheduled
        } else if keyEvent.isRepeat && !audioEngine.failed {
            return
        } else {
            result = .failed
        }
        if backgroundPlayback != result { backgroundPlayback = result }
    }

    private func syncLaunchAtLogin() {
        do {
            if launchAtLoginManager.isEnabled() != launchAtLoginEnabled {
                try launchAtLoginManager.update(enabled: launchAtLoginEnabled)
            }
            launchAtLoginError = nil
        } catch {
            hasLoadedSettings = false
            launchAtLoginEnabled = launchAtLoginManager.isEnabled()
            hasLoadedSettings = true
            launchAtLoginError = error.localizedDescription
            ClackinatorLogger.app.error("Launch at login update failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
