// swift-tools-version: 6.4

import PackageDescription

// The linker map is written by the Application's final link only, to a
// location which is the same for every build system.
let linkerMap = Context.packageDirectory + "/.build/Application.mangled.map"

let package = Package(
  name: "RP2040",
  products: [
    .executable(name: "Application", targets: ["Application"])
  ],
  dependencies: [
    .package(
      name: "swift-embedded-examples", path: "..", traits: ["StaticHeap"])
  ],
  targets: [
    .executableTarget(
      name: "Application",
      dependencies: [
        "RP2040",
        .product(
          name: "EmbeddedPlatform", package: "swift-embedded-examples"),
      ],
      linkerSettings: [
        .unsafeFlags(["-Xlinker", "-map", "-Xlinker", linkerMap])
      ]),
    .target(name: "Support"),
    .target(name: "RP2040", dependencies: ["Support"]),
  ])
