// swift-tools-version: 6.4

import PackageDescription

// The linker map is written by the Application's final link only, to a
// location which is the same for every build system.
let linkerMap = Context.packageDirectory + "/.build/Application.mangled.map"

let package = Package(
  name: "rpi-pico2-neopixel",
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
        "RP2350",
        "Support",
        .product(
          name: "EmbeddedPlatform", package: "swift-embedded-examples"),
      ],
      linkerSettings: [
        .unsafeFlags(["-Xlinker", "-map", "-Xlinker", linkerMap])
      ]),
    .target(
      name: "RP2350",
      dependencies: [
        .product(name: "MMIO", package: "swift-mmio")
      ],
      plugins: [
        .plugin(name: "SVD2SwiftPlugin", package: "swift-mmio")
      ]),
    .target(name: "Support"),
  ])
