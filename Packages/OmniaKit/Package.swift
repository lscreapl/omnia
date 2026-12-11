// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OmniaKit",
    defaultLocalization: "ru",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "OmniaDomain", targets: ["OmniaDomain"]),
        .library(name: "OmniaData", targets: ["OmniaData"]),
        .library(name: "OmniaServices", targets: ["OmniaServices"]),
    ],
    targets: [
        // Pure Swift: no SwiftUI / SwiftData. Builds and tests on Linux.
        .target(name: "OmniaDomain"),
        // SwiftData models, migrations, files, job queue. Apple platforms only (guarded by canImport).
        .target(name: "OmniaData", dependencies: ["OmniaDomain"]),
        // Network services: Groq, Open-Meteo. Foundation only.
        .target(name: "OmniaServices", dependencies: ["OmniaDomain"]),
        .testTarget(name: "OmniaDomainTests", dependencies: ["OmniaDomain", "OmniaServices"]),
    ],
    swiftLanguageModes: [.v6]
)
