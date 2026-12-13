// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeskPin",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DeskPin", targets: ["DeskPin"]),
    ],
    targets: [
        .executableTarget(
            name: "DeskPin",
            path: "Sources/DeskPin",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(
            name: "DeskPinTests",
            dependencies: ["DeskPin"],
            path: "Tests/DeskPinTests"
        ),
    ]
)
