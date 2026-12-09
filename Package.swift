// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "XLocation",
    defaultLocalization: "en",
    platforms: [
        .iOS("18.6"),
        .macOS("15.6"),
        .tvOS("18.6"),
        .watchOS("11.6")
    ],
    products: [
        .library(
            name: "XLocation",
            targets: ["XLocation"]),
    ],
    targets: [
        .target(
            name: "XLocation"),
        .testTarget(
            name: "LocationTests",
            dependencies: ["XLocation"]),
    ]
)
