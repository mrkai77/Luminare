//
//  LuminareIconButtonStyle.swift
//  Luminare
//
//  Created by Kai Azim on 2026-11-23.
//

import SwiftUI

/// A plain icon button: secondary, and primary while it's pressed or what it opens is shown
public struct LuminareIconButtonStyle: ButtonStyle {
    @Environment(\.luminareAnimationFast) private var animationFast

    private let isActive: Bool

    /// - Parameter isActive: whether what the button opens is shown, which keeps it primary
    public init(isActive: Bool = false) {
        self.isActive = isActive
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = configuration.isPressed || isActive

        configuration.label
            .foregroundStyle(isHighlighted ? .primary : .secondary)
            .contentShape(.rect)
            .animation(animationFast, value: isHighlighted)
    }
}
