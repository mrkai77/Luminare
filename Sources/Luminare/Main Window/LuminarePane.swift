//
//  LuminarePane.swift
//  Luminare
//
//  Created by Kai Azim on 2024-09-29.
//

import Haze
import SwiftUI

/// A stylized pane that well distributes its content to cooperate with the ``LuminareWindow``.
public struct LuminarePane<Header, Content>: View where Header: View, Content: View {
    @Environment(\.luminareTitleBarHeight) private var titleBarHeight
    @Environment(\.colorScheme) private var colorScheme

    // MARK: Fields

    @ViewBuilder private var content: () -> Content, header: () -> Header

    /// How much of the content's own top padding sits under the header on macOS 26 and later, so content starts
    /// just below it rather than a full padding further down
    private let contentPaddingUnderHeader: CGFloat = 14

    // MARK: Initializers

    /// Initializes a ``LuminarePane``.
    ///
    /// - Parameters:
    ///   - content: the content view.
    ///   - header: the header that is located at the titleBar's position.
    public init(
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder header: @escaping () -> Header
    ) {
        self.content = content
        self.header = header
    }

    /// Initializes a ``LuminarePane`` where the header is a localized text.
    ///
    /// - Parameters:
    ///   - header: the header text.
    ///   - content: the content view.
    @_disfavoredOverload
    public init(
        _ header: some StringProtocol,
        @ViewBuilder content: @escaping () -> Content
    ) where Header == Text {
        self.init(content: content) {
            Text(header)
        }
    }

    /// Initializes a ``LuminarePane`` where the header is a localized text.
    ///
    /// - Parameters:
    ///   - headerKey: the `LocalizedStringKey` to look up the header text.
    ///   - content: the content view.
    public init(
        _ headerKey: LocalizedStringKey,
        @ViewBuilder content: @escaping () -> Content
    ) where Header == Text {
        self.init(content: content) {
            Text(headerKey)
        }
    }

    /// Initializes a ``LuminarePane`` where there is no header.
    ///
    /// - Parameters:
    ///   - content: the content view.
    public init(
        @ViewBuilder content: @escaping () -> Content
    ) where Header == EmptyView {
        self.init(content: content, header: { EmptyView() })
    }

    // MARK: Body

    public var body: some View {
        Group {
            if #available(macOS 26.0, *) {
                ZStack(alignment: .top) {
                    content()
                        .safeAreaPadding(.top, titleBarHeight - contentPaddingUnderHeader)
                        .mask { contentFade }

                    wrappedHeader
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(alignment: .top) { headerBlur }
                }
            } else {
                VStack(spacing: 0) {
                    wrappedHeader

                    Divider()
                        .zIndex(-1)

                    content()
                }
            }
        }
        .luminareListFixedHeight(until: .infinity)
    }

    private var contentFade: some View {
        VStack(spacing: 0) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.1),
                    .init(color: .black.opacity(0.15), location: 0.35),
                    .init(color: .black, location: 0.85)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: titleBarHeight + 14)

            Color.black
        }
    }

    private var headerBlur: some View {
        HazeEffect(
            maskProvider: LinearGradientMaskProvider(startPoint: .top, endPoint: .bottom, startOpacity: 1, endOpacity: 0),
            maxBlurRadius: 6,
            blurFill: colorScheme == .dark
                ? .init(radius: 16, lightenOpacity: 0.4, darkenOpacity: 0.6, normalOpacity: 0)
                : .init(radius: 16, lightenOpacity: 0.6, darkenOpacity: 0.4, normalOpacity: 0.25)
        )
        .frame(height: titleBarHeight + 6)
        .allowsHitTesting(false)
        .background(alignment: .top) {
            Color.clear
                .contentShape(.rect)
                .frame(height: titleBarHeight)
        }
    }

    private var wrappedHeader: some View {
        header()
            .luminareCornerRadius(8)
            .luminareMinHeight(26)
            .padding(.leading, 16) // TODO: expose pref keys to ignore leading/trailing padding
            .padding(.trailing, 8)
            .frame(height: titleBarHeight, alignment: .leading)
    }
}

// MARK: - Preview

@available(macOS 15.0, *)
#Preview(
    "LuminarePane",
    traits: .sizeThatFitsLayout
) {
    LuminarePane("Luminare") {
        Section("General") {
            LuminareToggle(
                "Launch at login",
                isOn: .constant(true)
            )

            LuminareToggle(
                "Hide menu bar icon",
                isOn: .constant(true)
            )

            LuminareSliderPicker(
                "Animation speed",
                ["Instant", "Fast", "Smooth"],
                selection: .constant("Fast")
            ) { speed in
                Text(speed)
                    .monospaced()
            }
        }

        Section("Window") {
            LuminareButton(
                "Debug",
                "Reset Window Frame"
            ) {}

            LuminareToggle(
                "Restore window frame on drag",
                isOn: .constant(true)
            )

            LuminareToggle(
                "Include padding",
                isOn: .constant(true)
            )
        }

        Section("Cursor") {
            LuminareToggle(
                "Use screen with cursor",
                isOn: .constant(true)
            )

            LuminareToggle(
                "Move cursor with window",
                isOn: .constant(true)
            )
        }
    }
    .luminareFormLayout(.form)
}
