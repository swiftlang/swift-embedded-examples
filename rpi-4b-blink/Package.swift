// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "rpi-4b-blink",
  products: [
    .executable(name: "Application", targets: ["Application"])
  ],
  dependencies: [
    .package(
      name: "swift-embedded-examples", path: "..", traits: ["StaticHeap"]),
    .package(
      url: "https://github.com/apple/swift-mmio.git",
      revision: "19a315db9ea5dbcc20edaff264d2494fc12ffcc2"),
  ],
  targets: [
    .executableTarget(
      name: "Application",
      dependencies: [
        .product(name: "MMIO", package: "swift-mmio"),
        "Support",
        .product(
          name: "EmbeddedPlatform", package: "swift-embedded-examples"),
      ]),
    .target(name: "Support"),
  ])
