// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "tutor_support_assistant",
    platforms: [.macOS(.v15)],
    dependencies: [
        // The published AppleSDK tag, same as the other tutor_* examples.
        .package(
            url: "https://github.com/TheStageAI/AppleSDK.git",
            exact: Version(1, 6, 0)
        )
    ],
    targets: [
        .executableTarget(
            name: "tutor_support_assistant",
            dependencies: [
                .product(name: "TheStageSDK", package: "AppleSDK")
            ],
            path: "Sources/tutor_support_assistant"
        )
    ]
)
