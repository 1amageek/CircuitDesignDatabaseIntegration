// swift-tools-version: 6.4
import PackageDescription

func releasedDependency(named name: String, exactVersion: Version) -> Package.Dependency {
    .package(
        url: "https://github.com/1amageek/\(name).git",
        exact: exactVersion
    )
}

let package = Package(
    name: "CircuitDesignDatabaseIntegration",
    platforms: [.macOS("27.0")],
    products: [
        .library(
            name: "CircuitDesignDatabaseSchema",
            targets: ["CircuitDesignDatabaseSchema"]
        ),
        .library(
            name: "CircuitDesignDatabaseRuntimeAdapter",
            targets: ["CircuitDesignDatabaseRuntimeAdapter"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/1amageek/CircuiteFoundation.git", exact: "26.1021.1"),
        .package(url: "https://github.com/1amageek/DesignDatabase.git", revision: "de202c729d1a1eb2d3aa6a3e2bbe1a12913eb058"),
        .package(url: "https://github.com/1amageek/CoreSpice.git", revision: "2b22cd478a03e2d119587d583b3e8e8a870f3de8"),
        .package(
            url: "https://github.com/1amageek/database-kit.git",
            exact: "26.0809.4"
        ),
        .package(
            url: "https://github.com/1amageek/database-types.git",
            exact: "26.0730.0"
        ),
        // Resolve the framework namespace API without importing StorageKit.
        .package(url: "https://github.com/1amageek/storage-kit.git", exact: "26.0807.0"),
        .package(
            url: "https://github.com/1amageek/database-framework.git",
            exact: "26.0809.1",
            traits: ["SQLite"]
        ),
    ],
    targets: [
        .target(
            name: "CircuitDesignDatabaseSchema",
            dependencies: [
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationCrypto", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "CoreSpiceIR", package: "CoreSpice"),
                .product(name: "DatabaseKit", package: "database-kit"),
                .product(name: "DatabaseTypes", package: "database-types"),
                .product(name: "DatabaseTypesFoundation", package: "database-types"),
            ],
            exclude: ["DESIGN.md"]
        ),
        .target(
            name: "CircuitDesignDatabaseRuntimeAdapter",
            dependencies: [
                "CircuitDesignDatabaseSchema",
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationCrypto", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "DesignDatabaseRuntime", package: "DesignDatabase"),
                .product(name: "Database", package: "database-framework"),
            ],
            exclude: ["DESIGN.md"]
        ),
        .testTarget(
            name: "CircuitDesignDatabaseIntegrationTests",
            dependencies: [
                "CircuitDesignDatabaseSchema",
                "CircuitDesignDatabaseRuntimeAdapter",
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationCrypto", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "DesignDatabaseRuntime", package: "DesignDatabase"),
                .product(name: "CoreSpiceIR", package: "CoreSpice"),
                .product(name: "Database", package: "database-framework"),
            ]
        ),
    ]
)
