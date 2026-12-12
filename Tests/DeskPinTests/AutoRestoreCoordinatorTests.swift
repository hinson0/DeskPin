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
            screenLocked: false,
            currentSpaceIndex: 1
        )
        #expect(action == .restoreAllForCurrentSpace(spaceIndex: 1))
        #expect(coordinator.cycleActive == true)
    }

    @Test func lockedDisplayChangeDefersUntilUnlockThenRestoresOnce() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: true)

        let onPlug = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: true,
            currentSpaceIndex: nil
        )
        #expect(onPlug == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        let onUnlock = coordinator.screenDidUnlock(autoRestoreEnabled: true, currentSpaceIndex: 1)
        #expect(onUnlock == .restoreAllForCurrentSpace(spaceIndex: 1))
        #expect(coordinator.pendingRestoreAfterUnlock == false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, currentSpaceIndex: 1) == .none)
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

        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: false, currentSpaceIndex: 1) == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == false)
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, currentSpaceIndex: 1) == .none)
    }

    @Test func ordinaryLockUnlockNeverTriggersRestore() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, currentSpaceIndex: 1) == .none)
        #expect(coordinator.cycleActive == false)
    }

    @Test func perSpaceRestoreTriggersOncePerSpaceEvenForSharedBundleIDs() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A+B",
                autoRestoreEnabled: true,
                screenLocked: false,
                currentSpaceIndex: 1
            ) == .restoreAllForCurrentSpace(spaceIndex: 1)
        )

        coordinator.recordRestoreOutcome(
            spaceIndex: 1,
            handledBundleIDs: ["com.google.Chrome", "one.md"],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == true)

        // Switching back to Space 1 does nothing.
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: 1) == .none
        )

        // Switching to Space 2 restores Space 2's full snapshot (plus excluding only handled legacy apps).
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: 2)
                == .restoreOnSpaceSwitch(spaceIndex: 2, excludingBundleIDs: ["com.google.Chrome", "one.md"])
        )

        // Swiping through a fullscreen Space (currentSpaceIndex == nil) mid-cycle
        // must not trigger legacy fallback or end the cycle prematurely.
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: nil) == .none
        )
        coordinator.recordRestoreOutcome(
            spaceIndex: nil,
            handledBundleIDs: [],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == true)

        coordinator.recordRestoreOutcome(
            spaceIndex: 2,
            handledBundleIDs: ["com.google.Chrome", "docker"],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )

        // All saved spaces done -> cycle ends.
        #expect(coordinator.cycleActive == false)
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: 2) == .none
        )
    }

    @Test func displayChangeWithAutoRestoreDisabledClearsStaleCycle() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)
        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            currentSpaceIndex: 1
        )
        #expect(coordinator.cycleActive == true)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A",
                autoRestoreEnabled: false,
                screenLocked: false,
                currentSpaceIndex: 1
            ) == .none
        )
        #expect(coordinator.cycleActive == false)
    }

    @Test func degradedNilSpaceIndexFallsBackToBundleIDDeduplication() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            currentSpaceIndex: nil
        )
        coordinator.recordRestoreOutcome(
            spaceIndex: nil,
            handledBundleIDs: ["one.md"],
            remainingCandidateSpaces: [],
            remainingLegacyBundleIDs: ["one.md", "chrome"]
        )

        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: nil)
                == .restoreOnSpaceSwitch(spaceIndex: nil, excludingBundleIDs: ["one.md"])
        )

        coordinator.recordRestoreOutcome(
            spaceIndex: nil,
            handledBundleIDs: ["chrome"],
            remainingCandidateSpaces: [],
            remainingLegacyBundleIDs: ["one.md", "chrome"]
        )
        #expect(coordinator.cycleActive == false)
    }

    @Test func emptyCandidateSetEndsCycleImmediately() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)
        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            currentSpaceIndex: 1
        )
        coordinator.recordRestoreOutcome(
            spaceIndex: 1,
            handledBundleIDs: [],
            remainingCandidateSpaces: [],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == false)
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: 2) == .none
        )
    }

    @Test func spaceSwitchIgnoredWhenLockedDisabledOrBeforeDisplayChange() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, currentSpaceIndex: 2) == .none
        )

        _ = coordinator.displayConfigurationSettled(
            current: "A",
            autoRestoreEnabled: true,
            screenLocked: false,
            currentSpaceIndex: 1
        )
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: false, currentSpaceIndex: 2) == .none
        )
        #expect(
            coordinator.activeSpaceDidChange(
                spaceRestoreEnabled: true,
                currentSpaceIndex: 2,
                screenLocked: true
            ) == .none
        )
    }
}
