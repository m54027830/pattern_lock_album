//
//  patternlockApp.swift
//  patternlock
//
//  Created by MATTHEW JOHN CARLSON on 2026/10/28.
//

import SwiftUI

@main
struct patternlockApp: App {
    var body: some Scene {
        WindowGroup {
            PatternAppRoot().screenshotProtected()
                .environment(\.allowsReviewCapture, DeveloperSettings.allowScreenCaptureForReview)
        }
    }
}
