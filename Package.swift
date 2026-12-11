// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Spendly",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SpendlyCore", targets: ["SpendlyCore"]),
        .library(name: "SpendlyUI", targets: ["SpendlyUI"]),
    ],
    targets: [
        // Models, repository, sync engine. No Firebase, no UI: fully unit-testable.
        .target(name: "SpendlyCore"),
        // SwiftUI screens built on SpendlyCore.
        .target(name: "SpendlyUI", dependencies: ["SpendlyCore"]),
        .testTarget(name: "SpendlyCoreTests", dependencies: ["SpendlyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
