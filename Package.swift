// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Cabinet",
    platforms: [.macOS(.v15), .iOS(.v18), .tvOS(.v18), .watchOS(.v11), .visionOS(.v2)],
    products: [
        .library(name: "Cabinet", targets: ["Cabinet"]),
        .library(name: "CabinetZip", targets: ["CabinetZip"])
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.21"),
        .package(url: "https://github.com/swiftlang/swift-docc-plugin", exact: "1.5.0")
    ],
    targets: [
        .target(name: "Cabinet"),
        .target(name: "CabinetZip", dependencies: ["Cabinet", .product(name: "ZIPFoundation", package: "ZIPFoundation")]),
        .testTarget(name: "CabinetTests", dependencies: ["Cabinet"]),
        .testTarget(name: "CabinetZipTests", dependencies: ["CabinetZip", .product(name: "ZIPFoundation", package: "ZIPFoundation")])
    ],
    swiftLanguageModes: [.v6]
)
