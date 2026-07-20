// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DownloadManager",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DownloadManager",
            path: "Sources/DownloadManager",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "DownloadManagerTests",
            dependencies: ["DownloadManager"],
            path: "Tests/DownloadManagerTests"
        )
    ]
)
