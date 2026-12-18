// swift-tools-version: 6.2
// Exposes MirageKit to other apps, which depend on this repository by URL. Mirage itself uses Packages/* as
// local packages; keep the targets and settings here in step with their manifests.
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
  name: "Mirage",
  platforms: [.macOS(.v14), .iOS(.v17)],
  products: [
    .library(name: "MirageKit", targets: ["MirageKit"]),
  ],
  targets: [
    .target(
      name: "MirageKit",
      path: "Packages/MirageKit/Sources/MirageKit",
      swiftSettings: swiftSettings
    ),
    .testTarget(
      name: "MirageKitTests",
      dependencies: ["MirageKit"],
      path: "Packages/MirageKit/Tests/MirageKitTests",
      swiftSettings: swiftSettings
    ),
  ],
  swiftLanguageModes: [.v5]
)
