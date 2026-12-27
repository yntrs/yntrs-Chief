// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "YntrsChief",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "YntrsChief", targets: ["YntrsChief"]),
        .library(name: "YntrsChiefCore", targets: ["YntrsChiefCore"])
    ],
    targets: [
        .target(
            name: "YntrsChiefCore",
            path: "Sources/YntrsChiefCore"
        ),
        .executableTarget(
            name: "YntrsChief",
            dependencies: ["YntrsChiefCore"],
            path: "Sources/YntrsChief",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "YntrsChiefCoreTests",
            dependencies: ["YntrsChiefCore"],
            path: "Tests/YntrsChiefCoreTests"
        )
    ]
)
