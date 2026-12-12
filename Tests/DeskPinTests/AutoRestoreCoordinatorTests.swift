import Testing
@testable import DeskPin

@Suite("Auto-restore coordinator")
struct AutoRestoreCoordinatorTests {
    @Test func unlockedDisplayChangeTriggersImmediateRestoreAndStartsCycle() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        let action = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false
        )
        #expect(action == .restoreAllForCurrentSpace)
        #expect(coordinator.cycleActive == true)
    }

    @Test func lockedDisplayChangeDefersUntilUnlockThenRestoresOnce() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: true)

        let onPlug = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: true
        )
        #expect(onPlug == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        let onUnlock = coordinator.screenDidUnlock(autoRestoreEnabled: true)
        #expect(onUnlock == .restoreAllForCurrentSpace)
        #expect(coordinator.pendingRestoreAfterUnlock == false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true) == .none)
    }

    @Test func disablingAutoRestoreBeforeUnlockClearsPendingDeferredRestore() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: true)

        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: true
        )
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: false) == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == false)
        // Re-enabling later must not replay stale unlock restore.
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true) == .none)
    }

    @Test func ordinaryLockUnlockNeverTriggersRestore() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true) == .none)
        #expect(coordinator.cycleActive == false)
    }

    @Test func spaceSwitchRestoresRemainingAppsOncePerCycle() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A+B",
                autoRestoreEnabled: true,
                screenLocked: false
            ) == .restoreAllForCurrentSpace
        )

        let runningSaved: Set<String> = ["one.md", "chrome", "chatgpt"]
        coordinator.recordRestoredApps(["one.md"], remainingCandidateBundleIDs: runningSaved)

        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true)
                == .restoreRemainingApps(excluding: ["one.md"])
        )

        coordinator.recordRestoredApps(["chrome", "chatgpt"], remainingCandidateBundleIDs: runningSaved)

        #expect(coordinator.cycleActive == false)
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true) == .none)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A",
                autoRestoreEnabled: true,
                screenLocked: false
            ) == .restoreAllForCurrentSpace
        )
        #expect(coordinator.restoredBundleIDsInCycle.isEmpty)
        #expect(coordinator.cycleActive == true)
    }

    @Test func emptyCandidateSetEndsCycleImmediately() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)
        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false
        )
        coordinator.recordRestoredApps([], remainingCandidateBundleIDs: [])
        #expect(coordinator.cycleActive == false)
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true) == .none)
    }

    @Test func spaceSwitchIgnoredWhenLockedDisabledOrBeforeDisplayChange() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true) == .none)

        _ = coordinator.displayConfigurationSettled(
            current: "A",
            autoRestoreEnabled: true,
            screenLocked: false
        )
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: false) == .none)
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, screenLocked: true) == .none)
    }

    @Test func transientEmptyDisplayDoesNotTriggerOrClearBaseline() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "",
                autoRestoreEnabled: true,
                screenLocked: false
            ) == .none
        )
        #expect(coordinator.previousFingerprint == "A+B")
    }
}
