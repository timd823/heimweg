// swift-tools-version:5.9
// Nur für die Tests der Logik unter Linux. Die App selbst entsteht aus project.yml.
import PackageDescription

let package = Package(
    name: "HeimwegKern",
    targets: [
        .target(name: "HeimwegKern", path: "Kern"),
        .testTarget(name: "KernTests", dependencies: ["HeimwegKern"], path: "Tests/KernTests"),
    ]
)
