// swift-tools-version:5.5
// HydroidView, the views of hydroid-view for iOS, over the C API of the view core it shares with the
// other platforms (core/).
import PackageDescription

let package = Package(
  name: "hydroid-view",
  platforms: [.iOS(.v13)],
  products: [.library(name: "HydroidView", targets: ["HydroidView"])],
  targets: [
    .target(name: "CHydroidView", path: "core", exclude: ["CMakeLists.txt"], sources: ["src"]),
    .target(name: "HydroidView", dependencies: ["CHydroidView"], path: "ios/Sources/HydroidView"),
    .testTarget(
      name: "HydroidViewTests", dependencies: ["HydroidView", "CHydroidView"],
      path: "ios/Tests/HydroidViewTests"),
  ],
  cxxLanguageStandard: .cxx17)
