// swift-tools-version: 6.0
import PackageDescription

/// Paquet SwiftPM volontairement limité au domaine métier pur.
///
/// Il permet d'exécuter les tests des calculs de séries, fréquences et
/// statistiques sous Linux (`swift test`), sans SwiftUI ni SwiftData.
/// Le projet Xcode complet reste généré par XcodeGen via `project.yml`.
let package = Package(
    name: "HabitFlowDomain",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "HabitFlowDomain", targets: ["HabitFlowDomain"])
    ],
    targets: [
        .target(
            name: "HabitFlowDomain",
            path: "Sources/Domain"
        ),
        .testTarget(
            name: "HabitFlowDomainTests",
            dependencies: ["HabitFlowDomain"],
            path: "Tests/DomainTests"
        )
    ]
)
