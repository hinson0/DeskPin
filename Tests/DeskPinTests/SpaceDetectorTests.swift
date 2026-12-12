import Testing
@testable import DeskPin

@Suite("Space detector parsing")
struct SpaceDetectorTests {
    @Test func parsesSharedMainDesktopIndicesAndSkipsFullscreen() {
        let payload: [[String: Any]] = [
            [
                "Display Identifier": "Main",
                "Current Space": ["ManagedSpaceID": 5, "type": 0],
                "Spaces": [
                    ["ManagedSpaceID": 1, "type": 0],
                    ["ManagedSpaceID": 12, "type": 4], // Fullscreen space skipped
                    ["ManagedSpaceID": 5, "type": 0],
                ],
            ],
        ]

        #expect(SpaceDetector.parseDesktopIndex(from: payload, preferredDisplayUUID: nil) == 2)
    }

    @Test func selectsPreferredDisplayWhenDisplaysHaveSeparateSpaces() {
        let payload: [[String: Any]] = [
            [
                "Display Identifier": "EXTERNAL-UUID",
                "Current Space": ["ManagedSpaceID": 20, "type": 0],
                "Spaces": [
                    ["ManagedSpaceID": 20, "type": 0],
                ],
            ],
            [
                "Display Identifier": "BUILTIN-UUID",
                "Current Space": ["ManagedSpaceID": 11, "type": 0],
                "Spaces": [
                    ["ManagedSpaceID": 10, "type": 0],
                    ["ManagedSpaceID": 11, "type": 0],
                ],
            ],
        ]

        #expect(
            SpaceDetector.parseDesktopIndex(from: payload, preferredDisplayUUID: "BUILTIN-UUID")
                == 2
        )
    }

    @Test func returnsNilOnFullscreenOrMalformedPayload() {
        let fullscreen: [[String: Any]] = [
            [
                "Display Identifier": "Main",
                "Current Space": ["ManagedSpaceID": 99, "type": 4],
                "Spaces": [
                    ["ManagedSpaceID": 1, "type": 0],
                    ["ManagedSpaceID": 99, "type": 4],
                ],
            ],
        ]
        #expect(SpaceDetector.parseDesktopIndex(from: fullscreen, preferredDisplayUUID: nil) == nil)
        #expect(SpaceDetector.parseDesktopIndex(from: [], preferredDisplayUUID: nil) == nil)
        #expect(SpaceDetector.parseDesktopIndex(from: [["Display Identifier": "Main"]], preferredDisplayUUID: nil) == nil)

        // Fallback to first display in clamshell (preferredDisplayUUID == nil, no "Main").
        let clamshell: [[String: Any]] = [
            [
                "Display Identifier": "EXTERNAL-1",
                "Current Space": ["ManagedSpaceID": 42, "type": 0],
                "Spaces": [
                    ["ManagedSpaceID": 41, "type": 0],
                    ["ManagedSpaceID": 42, "type": 0],
                ],
            ],
        ]
        #expect(SpaceDetector.parseDesktopIndex(from: clamshell, preferredDisplayUUID: nil) == 2)
    }
}
