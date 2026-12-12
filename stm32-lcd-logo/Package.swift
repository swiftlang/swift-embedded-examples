// swift-tools-version: 6.4

import PackageDescription

// The linker map is written by the Application's final link only, to a
// location which is the same for every build system.
let linkerMap = Context.packageDirectory + "/.build/Application.mangled.map"

let package = Package(
  name: "stm32-lcd-logo",
  products: [
    .executable(name: "Application", targets: ["Application"])
  ],
  dependencies: [
    .package(
      name: "swift-embedded-examples", path: "..", traits: ["StaticHeap"]),
    .package(
      url: "https://github.com/apple/swift-mmio",
      revision: "19a315db9ea5dbcc20edaff264d2494fc12ffcc2"),
  ],
  targets: [
    .executableTarget(
      name: "Application",
      dependencies: [
        .product(name: "MMIO", package: "swift-mmio"),
        "STM32F7X6",
        "Support",
        .product(
          name: "EmbeddedPlatform", package: "swift-embedded-examples"),
      ],
      swiftSettings: [
        .enableExperimentalFeature("InlineArrayTypeSugar"),
        .enableExperimentalFeature("SymbolLinkageMarkers"),
      ],
      linkerSettings: [
        .unsafeFlags(["-Xlinker", "-map", "-Xlinker", linkerMap])
      ]),
    // SVD2Swift \
    // --input Sources/STM32F7X6/stm32f7x6.patched.svd \
    // --output Sources/STM32F7X6 \
    // --access-level public \
    // --indentation-width 2 \
    // --peripherals FLASH GPIOA GPIOB GPIOC GPIOD GPIOE GPIOF GPIOG GPIOH GPIOI GPIOJ GPIOK LTDC RCC
    .target(
      name: "STM32F7X6",
      dependencies: [
        .product(name: "MMIO", package: "swift-mmio")
      ],
      plugins: [
        // Plugin disabled because SwiftPM is slow.
        // .plugin(name: "SVD2SwiftPlugin", package: "swift-mmio")
      ]),
    .target(name: "Support"),
  ])
