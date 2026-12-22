// swift-tools-version: 6.0
//
//  Package.swift
//  EzPlannerKit
//
//  Code shared by the EzPlanner app and its Quick Look extension:
//  the .ezmind / .ezgantt file format, mind map layout, and drawing helpers.
//

import PackageDescription

let package = Package(
    name: "EzPlannerKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "EzPlannerKit", targets: ["EzPlannerKit"])
    ],
    targets: [
        .target(name: "EzPlannerKit")
    ],
    // Match the app targets, which build in Swift 5 language mode.
    swiftLanguageModes: [.v5]
)
