// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "swift-embedded-examples",
  products: [
    .library(name: "EmbeddedSwift", targets: ["EmbeddedSwift"]),
    .library(name: "EmbeddedPlatform", targets: ["EmbeddedPlatform"]),
  ],
  traits: [
    .trait(name: "NoHeap"),
    .trait(name: "StaticHeap"),
    .trait(name: "LinkerHeap"),
    .trait(name: "C11Heap"),
    .trait(name: "POSIXHeap"),
    .default(enabledTraits: ["NoHeap"]),
  ],
  dependencies: [
    .package(
      url: "https://github.com/swiftlang/swift-docc-plugin", from: "1.1.0")
  ],
  targets: [
    .target(name: "EmbeddedSwift"),
    .target(
      name: "EmbeddedPlatform",
      swiftSettings: [.enableExperimentalFeature("Extern")]),
  ])
