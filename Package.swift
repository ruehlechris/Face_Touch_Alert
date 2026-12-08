// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "FaceTouchAlert",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "FaceTouchAlert",
            path: "Sources/FaceTouchAlert"
        )
    ]
)
