// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CountMyHoursLogic",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "CountMyHoursLogic", targets: ["CountMyHoursLogic"])],
    targets: [
        .target(name: "CountMyHoursLogic"),
        .testTarget(name: "CountMyHoursLogicTests", dependencies: ["CountMyHoursLogic"]),
    ]
)
