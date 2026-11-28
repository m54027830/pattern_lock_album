/// Local development switches for Debug builds.
nonisolated enum DeveloperSettings {
    /// Set to true, then rebuild and run the Debug configuration to test every Pro feature.
    /// Set back to false, rebuild, and relaunch to test normal purchases and free limits.
    static let enableProForTesting = false

    #if DEBUG
    /// Rebuild with this enabled to take screenshots and record the App Review walkthrough.
    static let allowScreenCaptureForReview = true
    #else
    static let allowScreenCaptureForReview = false
    #endif
}
