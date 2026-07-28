// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "HandyOCR",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "HandyOCR", targets: ["HandyOCR"]),
    ],
    targets: [
        .executableTarget(
            name: "HandyOCR",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("Vision"),
            ]
        ),
        .testTarget(name: "HandyOCRTests", dependencies: ["HandyOCR"], path: "tests/HandyOCRTests"),
    ]
)
