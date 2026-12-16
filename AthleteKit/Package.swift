// swift-tools-version:5.9
// Pure-Swift logging logic for Healthy Athlete. No SwiftUI/SwiftData here,
// so it builds and tests on Linux as well as on Apple platforms.
import PackageDescription

let package = Package(
    name: "AthleteKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AthleteKit", targets: ["AthleteKit"]),
    ],
    targets: [
        .target(name: "AthleteKit"),
        .testTarget(name: "AthleteKitTests", dependencies: ["AthleteKit"]),
    ]
)
