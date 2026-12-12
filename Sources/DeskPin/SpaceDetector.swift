import Darwin
import Foundation

/// Read-only detector for the active macOS Space (desktop index 1, 2, ..., fullscreen, or unavailable).
/// Dynamically loads SkyLight symbols via `dlsym` without modifying SIP; returns `.unavailable`
/// safely if symbols cannot be resolved.
enum SpaceDetector {
    enum SpaceLocation: Equatable, Sendable {
        /// Standard desktop Space (1-based: 桌面 1, 2, ...).
        case desktop(Int)
        /// macOS fullscreen or split-view Space (`type != 0`).
        case fullscreen
        /// SkyLight symbols or display metadata unavailable.
        case unavailable

        var desktopIndex: Int? {
            if case .desktop(let index) = self { return index }
            return nil
        }
    }

    private struct SkyLightAPI: @unchecked Sendable {
        typealias MainConnectionFn = @convention(c) () -> Int32
        typealias CopyManagedDisplaySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?

        let mainConnection: MainConnectionFn
        let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFn

        static let shared: SkyLightAPI? = {
            guard let handle = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
                RTLD_LAZY
            ) else {
                return nil
            }
            guard let connSym = dlsym(handle, "SLSMainConnectionID"),
                  let spacesSym = dlsym(handle, "SLSCopyManagedDisplaySpaces") else {
                dlclose(handle)
                return nil
            }
            return SkyLightAPI(
                mainConnection: unsafeBitCast(connSym, to: MainConnectionFn.self),
                copyManagedDisplaySpaces: unsafeBitCast(spacesSym, to: CopyManagedDisplaySpacesFn.self)
            )
        }()
    }

    static func currentDesktopSpaceIndex(preferredDisplayUUID: String? = nil) -> Int? {
        currentSpaceLocation(preferredDisplayUUID: preferredDisplayUUID).desktopIndex
    }

    static func currentSpaceLocation(preferredDisplayUUID: String? = nil) -> SpaceLocation {
        guard let api = SkyLightAPI.shared else { return .unavailable }
        let cid = api.mainConnection()
        guard cid != 0,
              let managed = api.copyManagedDisplaySpaces(cid)?.takeRetainedValue() as? [[String: Any]] else {
            return .unavailable
        }
        return parseSpaceLocation(from: managed, preferredDisplayUUID: preferredDisplayUUID)
    }

    static func parseDesktopIndex(
        from managedDisplays: [[String: Any]],
        preferredDisplayUUID: String?
    ) -> Int? {
        parseSpaceLocation(from: managedDisplays, preferredDisplayUUID: preferredDisplayUUID).desktopIndex
    }

    static func parseSpaceLocation(
        from managedDisplays: [[String: Any]],
        preferredDisplayUUID: String?
    ) -> SpaceLocation {
        guard !managedDisplays.isEmpty else { return .unavailable }

        let targetDisplay: [String: Any]? =
            managedDisplays.first { ($0["Display Identifier"] as? String) == "Main" }
            ?? preferredDisplayUUID.flatMap { uuid in
                managedDisplays.first {
                    ($0["Display Identifier"] as? String)?
                        .caseInsensitiveCompare(uuid) == .orderedSame
                }
            }
            ?? managedDisplays.first

        guard let targetDisplay,
              let currentSpace = targetDisplay["Current Space"] as? [String: Any],
              let currentID = currentSpace["ManagedSpaceID"] as? Int,
              let spaces = targetDisplay["Spaces"] as? [[String: Any]] else {
            return .unavailable
        }

        // Standard desktop Spaces have type == 0; fullscreen Spaces have non-zero types.
        let desktopSpaces = spaces.filter { ($0["type"] as? Int) == 0 }
        if let index = desktopSpaces.firstIndex(where: {
            ($0["ManagedSpaceID"] as? Int) == currentID
        }) {
            return .desktop(index + 1)
        }
        if spaces.contains(where: { ($0["ManagedSpaceID"] as? Int) == currentID }) {
            return .fullscreen
        }
        return .unavailable
    }
}
