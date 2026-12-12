import Foundation

/// Pure state machine coordinating display-change, lock-screen deferred, and
/// space-switch automatic restores without direct AppKit/AX dependencies.
struct AutoRestoreCoordinator: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case none
        case restoreAllForCurrentSpace(spaceLocation: SpaceDetector.SpaceLocation)
        case restoreOnSpaceSwitch(spaceLocation: SpaceDetector.SpaceLocation, excludingBundleIDs: Set<String>)
    }

    private(set) var previousFingerprint: String = ""
    private(set) var isScreenLocked: Bool = false
    private(set) var pendingRestoreAfterUnlock: Bool = false
    private(set) var cycleActive: Bool = false
    private(set) var restoredSpaceIndicesInCycle: Set<Int> = []
    private(set) var restoredBundleIDsInCycle: Set<String> = []

    mutating func setBaseline(_ fingerprint: String, isScreenLocked: Bool = false) {
        previousFingerprint = fingerprint
        self.isScreenLocked = isScreenLocked
    }

    mutating func screenDidLock() {
        isScreenLocked = true
    }

    /// Clears lock state when display parameters are still settling so
    /// `displayConfigurationSettled` flushes any pending unlock restore cleanly.
    mutating func screenDidUnlockWhileDisplaysSettling() {
        isScreenLocked = false
    }

    mutating func screenDidUnlock(
        autoRestoreEnabled: Bool,
        spaceLocation: SpaceDetector.SpaceLocation = .unavailable
    ) -> Action {
        isScreenLocked = false
        guard pendingRestoreAfterUnlock else { return .none }
        pendingRestoreAfterUnlock = false
        guard autoRestoreEnabled else { return .none }
        startCycle()
        return .restoreAllForCurrentSpace(spaceLocation: spaceLocation)
    }

    /// Evaluates a settled display configuration change.
    /// - Empty `current` represents transient display sleep and leaves baseline intact.
    /// - Real display changes while locked defer one restore until unlock.
    mutating func displayConfigurationSettled(
        current: String,
        autoRestoreEnabled: Bool,
        screenLocked: Bool? = nil,
        spaceLocation: SpaceDetector.SpaceLocation = .unavailable
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard !current.isEmpty else { return .none }

        let displayChanged = !previousFingerprint.isEmpty && previousFingerprint != current
        let hasPendingUnlock = pendingRestoreAfterUnlock && !isScreenLocked
        guard displayChanged || hasPendingUnlock else {
            previousFingerprint = current
            return .none
        }

        previousFingerprint = current
        guard autoRestoreEnabled else {
            cycleActive = false
            pendingRestoreAfterUnlock = false
            return .none
        }

        if isScreenLocked {
            pendingRestoreAfterUnlock = true
            return .none
        }

        pendingRestoreAfterUnlock = false
        startCycle()
        return .restoreAllForCurrentSpace(spaceLocation: spaceLocation)
    }

    mutating func activeSpaceDidChange(
        spaceRestoreEnabled: Bool,
        spaceLocation: SpaceDetector.SpaceLocation = .unavailable,
        screenLocked: Bool? = nil
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard spaceRestoreEnabled && cycleActive && !isScreenLocked else {
            return .none
        }

        switch spaceLocation {
        case .desktop(let currentSpaceIndex):
            guard !restoredSpaceIndicesInCycle.contains(currentSpaceIndex) else {
                return .none
            }
            return .restoreOnSpaceSwitch(
                spaceLocation: .desktop(currentSpaceIndex),
                excludingBundleIDs: restoredBundleIDsInCycle
            )

        case .fullscreen:
            return .none

        case .unavailable:
            guard restoredSpaceIndicesInCycle.isEmpty else {
                return .none
            }
            return .restoreOnSpaceSwitch(
                spaceLocation: .unavailable,
                excludingBundleIDs: restoredBundleIDsInCycle
            )
        }
    }

    /// Records the result of a restore pass and ends the active cycle once all
    /// saved spaces (and any unmigrated legacy running apps) have been handled.
    mutating func recordRestoreOutcome(
        spaceLocation: SpaceDetector.SpaceLocation,
        handledBundleIDs: Set<String>,
        remainingCandidateSpaces: Set<Int>,
        remainingLegacyBundleIDs: Set<String>
    ) {
        restoredBundleIDsInCycle.formUnion(handledBundleIDs)
        let legacyDone = remainingLegacyBundleIDs.isSubset(of: restoredBundleIDsInCycle)

        switch spaceLocation {
        case .desktop(let spaceIndex):
            restoredSpaceIndicesInCycle.insert(spaceIndex)
            let spacesDone = remainingCandidateSpaces.isSubset(of: restoredSpaceIndicesInCycle)
            if spacesDone && legacyDone {
                cycleActive = false
            }

        case .fullscreen:
            if remainingCandidateSpaces.isEmpty && legacyDone {
                cycleActive = false
            }

        case .unavailable:
            if legacyDone {
                cycleActive = false
            }
        }
    }

    private mutating func startCycle() {
        cycleActive = true
        restoredSpaceIndicesInCycle = []
        restoredBundleIDsInCycle = []
    }
}
