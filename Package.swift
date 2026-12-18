// swift-tools-version: 5.9
import PackageDescription
import Foundation

// Only the portable core and two existing Iron value sources belong to this package.
// SwiftPM also discovers Xcode resources outside explicit source lists.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let sources = ["Ledger/Core", "WorkoutDataKit/Model/Exercise.swift", "WorkoutDataKit/Extension/Array+uniq.swift"]
func exclusions(in directory: String) -> [String] {
    let children = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(directory).path)) ?? []
    return children.filter { !$0.hasPrefix(".") }.flatMap { child -> [String] in
        let path = directory.isEmpty ? child : directory + "/" + child
        if sources.contains(path) { return [] }
        if sources.contains(where: { $0.hasPrefix(path + "/") }) { return exclusions(in: path) }
        return [path]
    }
}

let package = Package(
    name: "LedgerCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "LedgerCore", path: ".", exclude: exclusions(in: ""),
                sources: sources, linkerSettings: [.linkedLibrary("bcrypt", .when(platforms: [.windows]))]),
        .testTarget(name: "LedgerCoreTests", dependencies: ["LedgerCore"], path: "LedgerTests")
    ]
)
