// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "Tars",
    platforms: [
        .iOS(.v11)
    ],
    products: [
        .library(
            name: "Tars",
            targets: ["Tars"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "Tars",
            dependencies: [],
            path: ".",
            sources: ["CocoaJCE", "Cpp"],
            publicHeadersPath: "CocoaJCE"
        )
    ]
) 