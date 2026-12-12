import Foundation

/// Pure state machine coordinating display-change, lock-screen deferred, and
/// space-switch automatic restores without direct AppKit/AX dependencies.
struct AutoRestoreCoordinator: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case none
        case restoreAllForCurrentSpace(spaceIndex: Int?)
        case restoreOnSpaceSwitch(spaceIndex: Int?, excludingBundleIDs: Set<String>)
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

    mutating func screenDidUnlock(
        autoRestoreEnabled: Bool,
        currentSpaceIndex: Int? = nil
    ) -> Action {
        isScreenLocked = false
        guard pendingRestoreAfterUnlock else { return .none }
        pendingRestoreAfterUnlock = false
        guard autoRestoreEnabled else { return .none }
        startCycle()
        return .restoreAllForCurrentSpace(spaceIndex: currentSpaceIndex)
    }

    /// Evaluates a settled display configuration change.
    /// - Empty `current` represents transient display sleep and leaves baseline intact.
    /// - Real display changes while locked defer one restore until unlock.
    mutating func displayConfigurationSettled(
        current: String,
        autoRestoreEnabled: Bool,
        screenLocked: Bool? = nil,
        currentSpaceIndex: Int? = nil
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard !current.isEmpty else { return .none }

        guard !previousFingerprint.isEmpty && previousFingerprint != current else {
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
        return .restoreAllForCurrentSpace(spaceIndex: currentSpaceIndex)
    }

    mutating func activeSpaceDidChange(
        spaceRestoreEnabled: Bool,
        currentSpaceIndex: Int? = nil,
        screenLocked: Bool? = nil
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard spaceRestoreEnabled && cycleActive && !isScreenLocked else {
            return .none
        }

        if let currentSpaceIndex {
            guard !restoredSpaceIndicesInCycle.contains(currentSpaceIndex) else {
                return .none
            }
            return .restoreOnSpaceSwitch(
                spaceIndex: currentSpaceIndex,
                excludingBundleIDs: restoredBundleIDsInCycle
            )
        }

        // If we already know per-space tracking is active in this cycle (e.g.
        // user just swiped onto a macOS Fullscreen Space where currentSpaceIndex
        // is nil), wait until returning to a numbered desktop Space.
        guard restoredSpaceIndicesInCycle.isEmpty else {
            return .none
        }

        return .restoreOnSpaceSwitch(
            spaceIndex: nil,
            excludingBundleIDs: restoredBundleIDsInCycle
        )
    }

    /// Records the result of a restore pass and ends the active cycle once all
    /// saved spaces (and any unmigrated legacy running apps) have been handled.
    mutating func recordRestoreOutcome(
        spaceIndex: Int?,
        handledBundleIDs: Set<String>,
        remainingCandidateSpaces: Set<Int>,
        remainingLegacyBundleIDs: Set<String>
    ) {
        restoredBundleIDsInCycle.formUnion(handledBundleIDs)
        if let spaceIndex {
            restoredSpaceIndicesInCycle.insert(spaceIndex)
        }
        let spacesDone = remainingCandidateSpaces.isSubset(of: restoredSpaceIndicesInCycle)
        let legacyDone = remainingLegacyBundleIDs.isSubset(of: restoredBundleIDsInCycle)
        if spacesDone && legacyDone {
            cycleActive = false
        }
    }

    private mutating func startCycle() {
        cycleActive = true
        restoredSpaceIndicesInCycle = []
        restoredBundleIDsInCycle = []
    }
}
