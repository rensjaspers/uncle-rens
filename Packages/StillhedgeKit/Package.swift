// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StillhedgeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SharedModels", targets: ["SharedModels"]),
        .library(name: "FilteringCore", targets: ["FilteringCore"]),
        .library(name: "DNSCore", targets: ["DNSCore"]),
        .library(name: "Storage", targets: ["Storage"]),
        .library(name: "FilterListManager", targets: ["FilterListManager"]),
        .library(name: "Diagnostics", targets: ["Diagnostics"]),
        .executable(name: "filter-benchmark", targets: ["FilterBenchmark"])
    ],
    targets: [
        .target(name: "SharedModels"),
        .target(name: "FilteringCore", dependencies: ["SharedModels"]),
        .target(
            name: "CSystemResolver",
            linkerSettings: [.linkedLibrary("resolv", .when(platforms: [.iOS, .macOS]))]
        ),
        .target(name: "HTTPTransfer"),
        .target(name: "DNSCore", dependencies: ["CSystemResolver", "FilteringCore", "HTTPTransfer", "SharedModels"]),
        .target(name: "Storage", dependencies: ["SharedModels"]),
        .target(
            name: "FilterListManager",
            dependencies: ["FilteringCore", "HTTPTransfer", "SharedModels", "Storage"]),
        .target(name: "Diagnostics", dependencies: ["SharedModels", "Storage"]),
        .executableTarget(name: "FilterBenchmark", dependencies: ["FilteringCore", "SharedModels"]),
        .testTarget(name: "FilteringCoreTests", dependencies: ["FilteringCore", "SharedModels"]),
        .testTarget(name: "HTTPTransferTests", dependencies: ["HTTPTransfer"]),
        .testTarget(name: "DNSCoreTests", dependencies: ["DNSCore", "FilteringCore", "SharedModels"]),
        .testTarget(name: "StorageTests", dependencies: ["Storage", "SharedModels", "Diagnostics"]),
        .testTarget(
            name: "FilterListManagerTests",
            dependencies: ["FilterListManager", "FilteringCore", "SharedModels", "Storage"]
        )
    ],
    swiftLanguageModes: [.v6]
)
