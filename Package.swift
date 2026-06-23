// swift-tools-version: 5.9
// NOTE: This Package.swift is provided as a reference for the project structure.
// ClipVault requires AppKit/SwiftUI and must be built with Xcode on macOS.
// Use the ClipVault.xcodeproj file for building — not swift build.
//
// swift build does not support SwiftUI apps targeting macOS app bundles.
// Open ClipVault.xcodeproj in Xcode 15+ and press ⌘R to build and run.

import PackageDescription

let package = Package(
    name: "ClipVault",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "ClipVault", targets: ["ClipVault"])
    ],
    targets: [
        .executableTarget(
            name: "ClipVault",
            path: "ClipVault",
            // Links against system SQLite3 (included in macOS SDK)
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
