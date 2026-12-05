// swift-tools-version: 6.0
import Foundation
import PackageDescription

// CommandLineTools Swift 6.4 omits the TestingMacros dylib from swift-frontend's resolved plugins.
let cltTestingMacros = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
let testSwiftSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: cltTestingMacros)
    ? [.unsafeFlags(["-load-plugin-library", cltTestingMacros])]
    : []

let package = Package(
    name: "SimplicityFirst",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "SimplicityFirstCore", targets: ["SimplicityFirstCore"]),
        .executable(name: "SimplicityFirst", targets: ["SimplicityFirst"]),
    ],
    targets: [
        .target(
            name: "SimplicityFirstCore",
            path: "Sources/SimplicityFirstCore"
        ),
        .executableTarget(
            name: "SimplicityFirst",
            dependencies: ["SimplicityFirstCore"],
            path: "Sources/SimplicityFirst",
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/SimplicityFirst/Info.plist",
                ]),
            ]
        ),
        .testTarget(
            name: "SimplicityFirstTests",
            dependencies: ["SimplicityFirstCore"],
            path: "Tests/SimplicityFirstTests",
            swiftSettings: testSwiftSettings
        ),
    ]
)
