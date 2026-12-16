//
//  NSHapticFeedbackManager+Extensions.swift
//  Luminare
//
//  Created by Kai Azim on 2026-12-16.
//

import AppKit

extension NSHapticFeedbackManager {
    /// Skips the step made by the click itself, which the trackpad already clicks for.
    static func performSliderStep() {
        guard NSApp.currentEvent?.type != .leftMouseDown else { return }

        defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
    }
}
