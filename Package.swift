// swift-tools-version: 6.0
import Foundation
import PackageDescription

/// Linker order file that puts LLDGuard's zero word first in __data (see LLDGuard below).
let lldOrderFile = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Support/lld-order.txt").path

let package = Package(
    name: "WorldMap",
    platforms: [.watchOS(.v10)],
    products: [.library(name: "WorldMap", targets: ["WorldMap"])],
    targets: [
        .target(
            name: "WorldMap",
            dependencies: ["LLDGuard"],
            // Plain Swift 5 mode keeps the ClockKit delegate free of strict-concurrency noise.
            swiftSettings: [.swiftLanguageMode(.v5)],
            // -u: LLDGuard reaches the linker as an archive, and nothing references the symbol.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-u", "-Xlinker", "_world_map_lld_guard",
                                           "-Xlinker", "-order_file", "-Xlinker", lldOrderFile])]
        ),
        // The SDK links with LLD, which writes each arm64_32 lazy symbol pointer as 8 bytes with
        // a 4-byte stride, so the last one spills 4 zero bytes into the first word of __data.
        // On 2026-12-07 that word was ComplicationController's first field offset: the init then
        // overwrote the object's isa and every launch crashed. LLD's other way out, chained fixups
        // (-fixup_chains), is refused for arm64_32. LLDGuard is a zero word that takes the spill.
        .target(name: "LLDGuard"),
    ]
)
