// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OmniaServer",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "omnia-server", targets: ["OmniaServer"]),
    ],
    dependencies: [
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.20.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
        .package(path: "../Packages/OmniaKit"),
    ],
    targets: [
        // Routes and storage, testable without binding a port.
        .target(
            name: "OmniaServerCore",
            dependencies: [
                .product(name: "Hummingbird", package: "hummingbird"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "OmniaDomain", package: "OmniaKit"),
            ]
        ),
        .executableTarget(name: "OmniaServer", dependencies: ["OmniaServerCore"]),
        .testTarget(
            name: "OmniaServerTests",
            dependencies: [
                "OmniaServerCore",
                .product(name: "HummingbirdTesting", package: "hummingbird"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
