// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Luminare",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "Luminare",
            targets: ["Luminare"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-docc-plugin", from: "1.0.0"),
        .package(url: "https://github.com/lorenzofiamingo/swiftui-variadic-views", from: "1.0.0"),
        .package(url: "https://github.com/siteline/swiftui-introspect", from: "1.0.0"),
        .package(url: "https://github.com/MrKai77/Haze", branch: "main")
    ],
    targets: [
        .target(
            name: "Luminare",
            dependencies: [
                .product(name: "VariadicViews", package: "swiftui-variadic-views"),
                .product(name: "SwiftUIIntrospect", package: "swiftui-introspect"),
                .product(name: "Haze", package: "Haze")
            ]
        ),
        .testTarget(
            name: "LuminareTests",
            dependencies: [
                "Luminare"
            ]
        )
    ]
)
