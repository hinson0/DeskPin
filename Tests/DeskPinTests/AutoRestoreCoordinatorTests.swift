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

        // Plugged HDMI while locked: do not fire prematurely.
        let onPlug = coordinator.displayConfigurationSettled(
            current: "A+B",
            autoRestoreEnabled: true,
            screenLocked: true
        )
        #expect(onPlug == .none)
        #expect(coordinator.pendingRestoreAfterUnlock == true)

        // Unlock: fires once.
        let onUnlock = coordinator.screenDidUnlock(autoRestoreEnabled: true)
        #expect(onUnlock == .restoreAllForCurrentSpace)
        #expect(coordinator.pendingRestoreAfterUnlock == false)

        // Subsequent lock + unlock without display change: does nothing.
        coordinator.screenDidLock()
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

        // Space 1 restored One Markdown; Chrome & ChatGPT live on Space 2.
        let allSaved: Set<String> = ["one.md", "chrome", "chatgpt"]
        coordinator.recordRestoredApps(["one.md"], allSavedBundleIDs: allSaved)

        // Switch to Space 2 -> restores remaining excluding one.md.
        #expect(
            coordinator.activeSpaceDidChange(spaceRestoreEnabled: true)
                == .restoreRemainingApps(excluding: ["one.md"])
        )

        coordinator.recordRestoredApps(["chrome", "chatgpt"], allSavedBundleIDs: allSaved)

        // All saved apps handled -> cycle ends; user can move windows freely now.
        #expect(coordinator.cycleActive == false)
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true) == .none)

        // Unplugging HDMI starts a fresh cycle.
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

    @Test func spaceSwitchIgnoredWhenToggleDisabledOrBeforeDisplayChange() {
        var coordinator = AutoRestoreCoordinator()
        coordinator.setBaseline("A+B", isScreenLocked: false)

        // No display change cycle active yet.
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: true) == .none)

        // Even during an active cycle, respect disabled toggle.
        _ = coordinator.displayConfigurationSettled(
            current: "A",
            autoRestoreEnabled: true,
            screenLocked: false
        )
        #expect(coordinator.activeSpaceDidChange(spaceRestoreEnabled: false) == .none)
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
