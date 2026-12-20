// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Fwoosh",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "FwooshCore"),
        .executableTarget(name: "Fwoosh", dependencies: ["FwooshCore"]),
        // Vérifications automatiques : `swift run FwooshCheck`
        .executableTarget(name: "FwooshCheck", dependencies: ["FwooshCore"]),
    ]
)
