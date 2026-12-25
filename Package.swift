// swift-tools-version: 5.9
import PackageDescription
// CryptoKit is built in on Apple platforms. swift-crypto stands in for it where the tests run on Linux.
let package = Package(name: "QuillCore", products: [.library(name: "QuillCore", targets: ["QuillCore"])], dependencies: [.package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")], targets: [.target(name: "QuillCore", dependencies: [.product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))], path: "Quill/Core"), .testTarget(name: "QuillCoreTests", dependencies: ["QuillCore"], path: "Tests/QuillCoreTests")])
