// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LedgerCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "LedgerCore", path: ".", sources: [
            "Ledger/Core", "WorkoutDataKit/Model/Exercise.swift", "WorkoutDataKit/Extension/Array+uniq.swift"
        ]),
        .testTarget(name: "LedgerCoreTests", dependencies: ["LedgerCore"], path: "LedgerTests")
    ]
)
