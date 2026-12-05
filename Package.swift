// swift-tools-version: 6.0
import Foundation
import PackageDescription

// CommandLineTools Swift 6.4 omits the TestingMacros dylib from swift-frontend's resolved plugins.
let cltTestingMacros = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
let testSwiftSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: cltTestingMacros)
    ? [.unsafeFlags(["-load-plugin-library", cltTestingMacros])]
    : []

let package = Package(
    name: "MacGuard",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "MacGuardCore", targets: ["MacGuardCore"]),
        .executable(name: "MacGuard", targets: ["MacGuard"]),
    ],
    targets: [
        .target(
            name: "MacGuardCore",
            path: "Sources/MacGuardCore"
        ),
        .executableTarget(
            name: "MacGuard",
            dependencies: ["MacGuardCore"],
            path: "Sources/MacGuard",
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/MacGuard/Info.plist",
                ]),
            ]
        ),
        .testTarget(
            name: "MacGuardTests",
            dependencies: ["MacGuardCore"],
            path: "Tests/MacGuardTests",
            swiftSettings: testSwiftSettings
        ),
    ]
)
