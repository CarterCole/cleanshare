// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LinkCleaner",
    platforms: [.macOS(.v15), .iOS(.v17)],
    products: [.library(name: "LinkCleaner", targets: ["LinkCleaner"])],
    targets: [
        .target(name: "LinkCleaner"),
        .testTarget(name: "LinkCleanerTests", dependencies: ["LinkCleaner"]),
    ]
)
