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
            spaceLocation: .desktop(1)
        )
        #expect(action == .restoreAllForCurrentSpace(spaceLocation: .desktop(1)))
        #expect(coordinator.cycleActive == true)
    }

    @Test func lockedDisplayChangeDefersUntilUnlockThenRestoresOnce() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: true)

        let onPlug = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: true,
            spaceLocation: .unavailable
        )
        #expect(onPlug == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        let onUnlock = coordinator.screenDidUnlock(autoRestoreEnabled: true, spaceLocation: .desktop(1))
        #expect(onUnlock == .restoreAllForCurrentSpace(spaceLocation: .desktop(1)))
        #expect(coordinator.pendingRestoreAfterUnlock == false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, spaceLocation: .desktop(1)) == .none)
    }

    @Test func unlockWhileDisplaysSettlingFlushesOnceDisplaySettles() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: true)

        // While still locked, display settles to A+B and defers unlock restore.
        #expect(
            coordinator.displayConfigurationSettled(
                current: "A+B",
                autoRestoreEnabled: true,
                screenLocked: true,
                spaceLocation: .unavailable
            ) == .none
        )
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        // Unlock happens while displayTimer is still active -> defer to display settle.
        coordinator.screenDidUnlockWhileDisplaysSettling()
        #expect(coordinator.isScreenLocked == false)
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        // Even if settled fingerprint matches A+B, pending unlock restore flushes once.
        let flushed = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            spaceLocation: .desktop(1)
        )
        #expect(flushed == .restoreAllForCurrentSpace(spaceLocation: .desktop(1)))
        #expect(coordinator.pendingRestoreAfterUnlock == false)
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

        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: false, spaceLocation: .desktop(1)) == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == false)
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, spaceLocation: .desktop(1)) == .none)
    }

    @Test func ordinaryLockUnlockNeverTriggersRestore() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        coordinator.screenDidLock()
        #expect(coordinator.screenDidUnlock(autoRestoreEnabled: true, spaceLocation: .desktop(1)) == .none)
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
                spaceLocation: .desktop(1)
            ) == .restoreAllForCurrentSpace(spaceLocation: .desktop(1))
        )

        coordinator.recordRestoreOutcome(
            spaceLocation: .desktop(1),
            handledBundleIDs: ["com.google.Chrome", "one.md"],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == true)

        // Switching back to Space 1 does nothing.
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(1)) == .none
        )

        // Switching to Space 2 restores Space 2's full snapshot (plus excluding only handled legacy apps).
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(2))
                == .restoreOnSpaceSwitch(spaceLocation: .desktop(2), excludingBundleIDs: ["com.google.Chrome", "one.md"])
        )

        // Swiping through a fullscreen Space mid-cycle must not restore or end the cycle.
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .fullscreen) == .none
        )
        coordinator.recordRestoreOutcome(
            spaceLocation: .fullscreen,
            handledBundleIDs: [],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == true)

        coordinator.recordRestoreOutcome(
            spaceLocation: .desktop(2),
            handledBundleIDs: ["com.google.Chrome", "docker"],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: []
        )

        // All saved spaces done -> cycle ends.
        #expect(coordinator.cycleActive == false)
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(2)) == .none
        )
    }

    @Test func displayChangeOnFullscreenDefersPerSpaceRestoreUntilExitingFullscreen() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A+B",
                autoRestoreEnabled: true,
                screenLocked: false,
                spaceLocation: .fullscreen
            ) == .restoreAllForCurrentSpace(spaceLocation: .fullscreen)
        )
        coordinator.recordRestoreOutcome(
            spaceLocation: .fullscreen,
            handledBundleIDs: [],
            remainingCandidateSpaces: [1],
            remainingLegacyBundleIDs: []
        )
        // Cycle stays active until user exits fullscreen onto a numbered desktop.
        #expect(coordinator.cycleActive == true)
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .fullscreen) == .none
        )
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(1))
                == .restoreOnSpaceSwitch(spaceLocation: .desktop(1), excludingBundleIDs: [])
        )
    }

    @Test func displayChangeWithAutoRestoreDisabledClearsStaleCycle() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)
        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            spaceLocation: .desktop(1)
        )
        #expect(coordinator.cycleActive == true)

        #expect(
            coordinator.displayConfigurationSettled(
                current: "A",
                autoRestoreEnabled: false,
                screenLocked: false,
                spaceLocation: .desktop(1)
            ) == .none
        )
        #expect(coordinator.cycleActive == false)
    }

    @Test func degradedUnavailableSpaceFallsBackToBundleIDDeduplicationAndTerminatesCycle() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A", isScreenLocked: false)

        _ = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: false,
            spaceLocation: .unavailable
        )
        // Even when saved records have space indices ([1, 2]), degraded unavailable
        // mode relies on bundleID completion so the cycle still ends cleanly.
        coordinator.recordRestoreOutcome(
            spaceLocation: .unavailable,
            handledBundleIDs: ["one.md"],
            remainingCandidateSpaces: [1, 2],
            remainingLegacyBundleIDs: ["one.md", "chrome"]
        )
        #expect(coordinator.cycleActive == true)

        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .unavailable)
                == .restoreOnSpaceSwitch(spaceLocation: .unavailable, excludingBundleIDs: ["one.md"])
        )

        coordinator.recordRestoreOutcome(
            spaceLocation: .unavailable,
            handledBundleIDs: ["chrome"],
            remainingCandidateSpaces: [1, 2],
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
            spaceLocation: .desktop(1)
        )
        coordinator.recordRestoreOutcome(
            spaceLocation: .desktop(1),
            handledBundleIDs: [],
            remainingCandidateSpaces: [],
            remainingLegacyBundleIDs: []
        )
        #expect(coordinator.cycleActive == false)
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(2)) == .none
        )
    }

    @Test func spaceSwitchIgnoredWhenLockedDisabledOrBeforeDisplayChange() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true, spaceLocation: .desktop(2)) == .none
        )

        _ = coordinator.displayConfigurationSettled(
            current: "A",
            autoRestoreEnabled: true,
            screenLocked: false,
            spaceLocation: .desktop(1)
        )
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: false, spaceLocation: .desktop(2)) == .none
        )
        #expect(
            coordinator.activeSpaceDidChange(
                spaceRestoreEnabled: true,
                spaceLocation: .desktop(2),
                screenLocked: true
            ) == .none
        )
    }
}
