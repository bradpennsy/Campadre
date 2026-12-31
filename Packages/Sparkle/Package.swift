// swift-tools-version:6.0
import PackageDescription

// Sparkle installs new versions of Campadre. Its own package would download 45 MB of history to get this one file.
// To move to a newer version, change the number, and the checksum to the one in that version's Package.swift:
// https://github.com/sparkle-project/Sparkle/blob/2.11.2/Package.swift
// Never go below 2.11.2: it fixes a security hole in apps without a paid Apple signature.
let package = Package(
    name: "Sparkle",
    platforms: [.macOS(.v15)],
    products: [.library(name: "Sparkle", targets: ["Sparkle"])],
    targets: [
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.11.2/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "0510ce38ba0f7404ea1898c90eb6126990f995fca74e6d0e6145651e5896fa68"
        ),
    ]
)
