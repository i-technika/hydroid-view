// swift-tools-version:5.5
// What an app may do with HydroidView, with nothing but its public API. The CI builds it for a
// device, as the tests only run in a simulator and see what is internal as well.
import PackageDescription

let package = Package(
  name: "Consumer",
  platforms: [.iOS(.v13)],
  products: [.library(name: "Consumer", targets: ["Consumer"])],
  dependencies: [.package(name: "hydroid-view", path: "../..")],
  targets: [
    .target(
      name: "Consumer", dependencies: [.product(name: "HydroidView", package: "hydroid-view")])
  ])
