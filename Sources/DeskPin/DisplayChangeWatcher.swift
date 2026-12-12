import AppKit
import CoreGraphics

/// Watches display configuration changes, screen lock/unlock, and Space switches,
/// delegating orchestration decisions to `AutoRestoreCoordinator`.
@MainActor
final class DisplayChangeWatcher: NSObject {
    struct RestoreOutcome: Equatable, Sendable {
        var spaceLocation: SpaceDetector.SpaceLocation
        var handledBundleIDs: Set<String>
        var remainingCandidateSpaces: Set<Int>
        var remainingLegacyBundleIDs: Set<String>

        static let empty = RestoreOutcome(
            spaceLocation: .unavailable,
            handledBundleIDs: [],
            remainingCandidateSpaces: [],
            remainingLegacyBundleIDs: []
        )
    }

    private let displaySettleDelay: TimeInterval
    private let unlockSettleDelay: TimeInterval
    private let spaceSettleDelay: TimeInterval
    private let isDisplayAutoRestoreEnabled: @MainActor () -> Bool
    private let isSpaceAutoRestoreEnabled: @MainActor () -> Bool
    private let onAction: @MainActor (AutoRestoreCoordinator.Action) -> RestoreOutcome

    private var coordinator = AutoRestoreCoordinator()
    private var displayTimer: Timer?
    private var unlockTimer: Timer?
    private var spaceTimer: Timer?
    private var isObserving = false

    init(
        displaySettleDelay: TimeInterval = 1.5,
        unlockSettleDelay: TimeInterval = 0.6,
        spaceSettleDelay: TimeInterval = 0.35,
        isDisplayAutoRestoreEnabled: @escaping @MainActor () -> Bool,
        isSpaceAutoRestoreEnabled: @escaping @MainActor () -> Bool,
        onAction: @escaping @MainActor (AutoRestoreCoordinator.Action) -> RestoreOutcome
    ) {
        self.displaySettleDelay = displaySettleDelay
        self.unlockSettleDelay = unlockSettleDelay
        self.spaceSettleDelay = spaceSettleDelay
        self.isDisplayAutoRestoreEnabled = isDisplayAutoRestoreEnabled
        self.isSpaceAutoRestoreEnabled = isSpaceAutoRestoreEnabled
        self.onAction = onAction
    }

    func start() {
        guard !isObserving else { return }
        coordinator.setBaseline(
            DisplayConfiguration.current().fingerprint,
            isScreenLocked: Self.currentSessionScreenLocked()
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(
            self,
            selector: #selector(screenLocked(_:)),
            name: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil
        )
        dnc.addObserver(
            self,
            selector: #selector(screenUnlocked(_:)),
            name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceChanged(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )

        isObserving = true
    }

    func stop() {
        guard isObserving else { return }
        NotificationCenter.default.removeObserver(
            self,
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        let dnc = DistributedNotificationCenter.default()
        dnc.removeObserver(self, name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dnc.removeObserver(self, name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        NSWorkspace.shared.notificationCenter.removeObserver(
            self,
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        displayTimer?.invalidate()
        displayTimer = nil
        unlockTimer?.invalidate()
        unlockTimer = nil
        spaceTimer?.invalidate()
        spaceTimer = nil
        isObserving = false
    }

    @objc private func screenParametersChanged(_ notification: Notification) {
        spaceTimer?.invalidate()
        spaceTimer = nil
        scheduleTimer(&displayTimer, delay: displaySettleDelay) { [weak self] in
            self?.settleDisplayChange()
        }
    }

    @objc private func screenLocked(_ notification: Notification) {
        unlockTimer?.invalidate()
        unlockTimer = nil
        spaceTimer?.invalidate()
        spaceTimer = nil
        coordinator.screenDidLock()
    }

    @objc private func screenUnlocked(_ notification: Notification) {
        scheduleTimer(&unlockTimer, delay: unlockSettleDelay) { [weak self] in
            self?.settleUnlock()
        }
    }

    @objc private func activeSpaceChanged(_ notification: Notification) {
        guard displayTimer == nil else { return }
        scheduleTimer(&spaceTimer, delay: spaceSettleDelay) { [weak self] in
            self?.settleSpaceChange()
        }
    }

    private func scheduleTimer(
        _ slot: inout Timer?,
        delay: TimeInterval,
        action: @escaping @MainActor () -> Void
    ) {
        slot?.invalidate()
        let timer = Timer(timeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated { action() }
        }
        RunLoop.main.add(timer, forMode: .common)
        slot = timer
    }

    private func settleDisplayChange() {
        displayTimer = nil
        let configuration = DisplayConfiguration.current()
        let locked = Self.currentSessionScreenLocked()
        let location = resolveCurrentSpaceLocation(for: configuration, locked: locked)
        let action = coordinator.displayConfigurationSettled(
            current: configuration.fingerprint,
            autoRestoreEnabled: isDisplayAutoRestoreEnabled(),
            screenLocked: locked,
            spaceLocation: location
        )
        execute(action)
    }

    private func settleUnlock() {
        unlockTimer = nil
        guard !Self.currentSessionScreenLocked() else { return }
        if displayTimer != nil {
            coordinator.screenDidUnlockWhileDisplaysSettling()
            return
        }
        let location = resolveCurrentSpaceLocation(for: DisplayConfiguration.current(), locked: false)
        let action = coordinator.screenDidUnlock(
            autoRestoreEnabled: isDisplayAutoRestoreEnabled(),
            spaceLocation: location
        )
        execute(action)
    }

    private func settleSpaceChange() {
        spaceTimer = nil
        guard displayTimer == nil else { return }
        let locked = Self.currentSessionScreenLocked()
        let location = resolveCurrentSpaceLocation(for: DisplayConfiguration.current(), locked: locked)
        let action = coordinator.activeSpaceDidChange(
            spaceRestoreEnabled: isSpaceAutoRestoreEnabled(),
            spaceLocation: location,
            screenLocked: locked
        )
        execute(action)
    }

    private func resolveCurrentSpaceLocation(
        for configuration: DisplayConfiguration,
        locked: Bool
    ) -> SpaceDetector.SpaceLocation {
        guard !locked else { return .unavailable }
        return SpaceDetector.currentSpaceLocation(
            preferredDisplayUUID: configuration.builtIn?.info.uuid
        )
    }

    private func execute(_ action: AutoRestoreCoordinator.Action) {
        guard action != .none else { return }
        let outcome = onAction(action)
        coordinator.recordRestoreOutcome(
            spaceLocation: outcome.spaceLocation,
            handledBundleIDs: outcome.handledBundleIDs,
            remainingCandidateSpaces: outcome.remainingCandidateSpaces,
            remainingLegacyBundleIDs: outcome.remainingLegacyBundleIDs
        )
    }

    private static func currentSessionScreenLocked() -> Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any],
              let locked = info["CGSSessionScreenIsLocked"] as? Bool else {
            return false
        }
        return locked
    }
}
