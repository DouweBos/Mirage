// swift-tools-version: 6.2
// Mirage's local package. The root Package.swift exposes the same target to other apps; keep the two in step.
import PackageDescription

let swiftSettings: [SwiftSetting] = [
  .defaultIsolation(MainActor.self),
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
  .enableUpcomingFeature("InferSendableFromCaptures"),
  .enableUpcomingFeature("GlobalActorIsolatedTypesUsability"),
  .enableUpcomingFeature("DisableOutwardActorInference"),
  .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
  name: "MirageKit",
  platforms: [.macOS(.v14), .iOS(.v17)],
  products: [
    .library(name: "MirageKit", targets: ["MirageKit"]),
  ],
  targets: [
    .target(
      name: "MirageKit",
      swiftSettings: swiftSettings
    ),
    .testTarget(
      name: "MirageKitTests",
      dependencies: ["MirageKit"],
      swiftSettings: swiftSettings
    ),
  ],
  swiftLanguageModes: [.v5]
)
