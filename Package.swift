// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "swift-embedded-examples",
  products: [
    .library(name: "EmbeddedSwift", targets: ["EmbeddedSwift"]),
    .library(
      name: "EmbeddedPlatformBareMetal", targets: ["EmbeddedPlatformBareMetal"]),
  ],
  traits: [
    .trait(name: "DefaultHeap"),
    .trait(name: "LinkerHeap"),
    .default(enabledTraits: ["DefaultHeap"]),
  ],
  dependencies: [
    .package(
      url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.1.0")
  ],
  targets: [
    .target(name: "EmbeddedSwift"),
    .target(
      name: "EmbeddedPlatformBareMetal",
      swiftSettings: [.enableExperimentalFeature("Extern")]),
  ])
