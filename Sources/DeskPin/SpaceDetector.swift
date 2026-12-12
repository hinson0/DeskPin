import Darwin
import Foundation

/// Read-only detector for the active standard macOS desktop index (1-based: 桌面 1, 2, ...).
/// Dynamically loads SkyLight symbols via `dlsym` without modifying SIP; returns `nil`
/// safely if symbols are unavailable or when on a fullscreen Space.
enum SpaceDetector {
    private struct SkyLightAPI: @unchecked Sendable {
        typealias MainConnectionFn = @convention(c) () -> Int32
        typealias CopyManagedDisplaySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?

        let mainConnection: MainConnectionFn
        let copyManagedDisplaySpaces: CopyManagedDisplaySpacesFn

        static let shared: SkyLightAPI? = {
            guard let handle = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
                RTLD_LAZY
            ),
                  let connSym = dlsym(handle, "SLSMainConnectionID"),
                  let spacesSym = dlsym(handle, "SLSCopyManagedDisplaySpaces") else {
                return nil
            }
            return SkyLightAPI(
                mainConnection: unsafeBitCast(connSym, to: MainConnectionFn.self),
                copyManagedDisplaySpaces: unsafeBitCast(spacesSym, to: CopyManagedDisplaySpacesFn.self)
            )
        }()
    }

    static func currentDesktopSpaceIndex(preferredDisplayUUID: String? = nil) -> Int? {
        guard let api = SkyLightAPI.shared else { return nil }
        let cid = api.mainConnection()
        guard cid != 0,
              let managed = api.copyManagedDisplaySpaces(cid)?.takeRetainedValue() as? [[String: Any]] else {
            return nil
        }
        return parseDesktopIndex(from: managed, preferredDisplayUUID: preferredDisplayUUID)
    }

    static func parseDesktopIndex(
        from managedDisplays: [[String: Any]],
        preferredDisplayUUID: String?
    ) -> Int? {
        guard !managedDisplays.isEmpty else { return nil }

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
            return nil
        }

        // Standard desktop Spaces have type == 0; fullscreen Spaces have non-zero types.
        let desktopSpaces = spaces.filter { ($0["type"] as? Int) == 0 }
        guard let index = desktopSpaces.firstIndex(where: {
            ($0["ManagedSpaceID"] as? Int) == currentID
        }) else {
            return nil
        }
        return index + 1
    }
}
