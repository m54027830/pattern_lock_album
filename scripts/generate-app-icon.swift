#!/usr/bin/env swift
import Foundation

// Refresh the picker, in-app, and web images from the approved primary icon.
let generator = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appending(path: "generate-alternate-app-icons.swift")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
process.arguments = ["swift", generator.path, "--primary-only"]
if CommandLine.arguments.contains("--draw-primary") {
    process.arguments?.append("--draw-primary")
}
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(process.terminationStatus) }
