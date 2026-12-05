// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorldMap",
    platforms: [.watchOS(.v10)],
    products: [.library(name: "WorldMap", targets: ["WorldMap"])],
    targets: [
        .target(
            name: "WorldMap",
            // Plain Swift 5 mode keeps the ClockKit delegate free of strict-concurrency noise.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
