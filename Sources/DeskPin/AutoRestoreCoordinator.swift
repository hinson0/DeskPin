import Foundation

/// Pure state machine coordinating display-change, lock-screen deferred, and
/// space-switch automatic restores without direct AppKit/AX dependencies.
struct AutoRestoreCoordinator: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case none
        case restoreAllForCurrentSpace
        case restoreRemainingApps(excluding: Set<String>)
    }

    private(set) var previousFingerprint: String = ""
    private(set) var isScreenLocked: Bool = false
    private(set) var pendingRestoreAfterUnlock: Bool = false
    private(set) var cycleActive: Bool = false
    private(set) var restoredBundleIDsInCycle: Set<String> = []

    mutating func setBaseline(_ fingerprint: String, isScreenLocked: Bool = false) {
        previousFingerprint = fingerprint
        self.isScreenLocked = isScreenLocked
    }

    mutating func screenDidLock() {
        isScreenLocked = true
    }

    mutating func screenDidUnlock(autoRestoreEnabled: Bool) -> Action {
        isScreenLocked = false
        guard pendingRestoreAfterUnlock else { return .none }
        pendingRestoreAfterUnlock = false
        guard autoRestoreEnabled else { return .none }
        startCycle()
        return .restoreAllForCurrentSpace
    }

    /// Evaluates a settled display configuration change.
    /// - Empty `current` represents transient display sleep and leaves baseline intact.
    /// - Real display changes while locked defer one restore until unlock.
    mutating func displayConfigurationSettled(
        current: String,
        autoRestoreEnabled: Bool,
        screenLocked: Bool? = nil
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard !current.isEmpty else { return .none }

        guard autoRestoreEnabled && !previousFingerprint.isEmpty && previousFingerprint != current else {
            previousFingerprint = current
            return .none
        }

        previousFingerprint = current
        if isScreenLocked {
            pendingRestoreAfterUnlock = true
            return .none
        }

        pendingRestoreAfterUnlock = false
        startCycle()
        return .restoreAllForCurrentSpace
    }

    mutating func activeSpaceDidChange(
        spaceRestoreEnabled: Bool,
        screenLocked: Bool? = nil
    ) -> Action {
        if let screenLocked {
            isScreenLocked = screenLocked
        }
        guard spaceRestoreEnabled && cycleActive && !isScreenLocked else {
            return .none
        }
        return .restoreRemainingApps(excluding: restoredBundleIDsInCycle)
    }

    mutating func recordRestoredApps(
        _ bundleIDs: Set<String>,
        allSavedBundleIDs: Set<String>? = nil
    ) {
        restoredBundleIDsInCycle.formUnion(bundleIDs)
        if let allSavedBundleIDs,
           !allSavedBundleIDs.isEmpty,
           allSavedBundleIDs.isSubset(of: restoredBundleIDsInCycle) {
            cycleActive = false
        }
    }

    private mutating func startCycle() {
        cycleActive = true
        restoredBundleIDsInCycle = []
    }
}
