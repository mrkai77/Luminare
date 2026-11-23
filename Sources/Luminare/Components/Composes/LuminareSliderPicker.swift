//
//  LuminareSliderPicker.swift
//  Luminare
//
//  Created by Kai Azim on 2024-04-14.
//

import SwiftUI

public enum LuminareSliderPickerLayout: Equatable, Hashable, Identifiable, Codable, Sendable {
    case regular
    case compact(textBoxWidth: CGFloat? = nil, moveTextBoxToLeadingOnDrag: Bool = false)

    public var id: Self { self }

    var controlSizeMinHeight: CGFloat? {
        switch self {
        case .regular:
            70
        case .compact:
            nil
        }
    }
}

public extension LuminareSliderPickerLayout {
    static var compact: Self { .compact() }
}

// MARK: - Slider Picker (Compose)

/// A stylized, composed picker for discrete values with a slider.
public struct LuminareSliderPicker<Label, Content, V>: View where Label: View, Content: View, V: Equatable {
    // MARK: Environments

    @Environment(\.luminareAnimation) private var animation
    @Environment(\.luminareSectionHorizontalPadding) private var horizontalPadding
    @Environment(\.luminareSliderPickerLayout) private var layout

    // MARK: Fields

    @ViewBuilder private var content: (V) -> Content, label: () -> Label

    private let options: [V]
    @Binding private var selection: V
    private let onEditingChanged: (Bool) -> ()
    private let onEditingCommit: () -> ()

    @State private var lastSelection: V
    @State private var isSliderHovering: Bool = false
    @State private var isSliderDebouncedHovering: Bool = false
    @State private var isSliderEditing: Bool = false
    @State private var composeWidth: CGFloat = .zero

    // MARK: Initializers

    /// Initializes a ``LuminareSliderPicker``.
    ///
    /// - Parameters:
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    ///   - label: the label.
    public init(
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (V) -> Content,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.content = content
        self.label = label
        self.options = options
        self._selection = selection
        self.lastSelection = selection.wrappedValue
        self.onEditingChanged = onEditingChanged
        self.onEditingCommit = onEditingCommit
    }

    /// Initializes a ``LuminareSliderPicker`` where the label is a localized text.
    ///
    /// - Parameters:
    ///   - title: the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    @_disfavoredOverload
    public init(
        _ title: some StringProtocol,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (V) -> Content
    ) where Label == Text {
        self.init(
            options,
            selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) { value in
            content(value)
        } label: {
            Text(title)
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the label is a localized text.
    ///
    /// - Parameters:
    ///   - titleKey: the `LocalizedStringKey` to look up the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    public init(
        _ titleKey: LocalizedStringKey,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (V) -> Content
    ) where Label == Text {
        self.init(
            options,
            selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) { value in
            content(value)
        } label: {
            Text(titleKey)
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content is a localized text.
    ///
    /// - Parameters:
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    ///   - label: the label.
    @_disfavoredOverload
    public init(
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        content: @escaping (V) -> some StringProtocol,
        @ViewBuilder label: @escaping () -> Label
    ) where Content == Text {
        self.init(
            options,
            selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) { value in
            Text(content(value))
        } label: {
            label()
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content is a localized text.
    ///
    /// - Parameters:
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - contentKey: the content generator that accepts a value.
    ///   - label: the label.
    public init(
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        contentKey: @escaping (V) -> LocalizedStringKey,
        @ViewBuilder label: @escaping () -> Label
    ) where Content == Text {
        self.init(
            options,
            selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) { value in
            Text(contentKey(value))
        } label: {
            label()
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content and the label are localized texts.
    ///
    /// - Parameters:
    ///   - title: the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    @_disfavoredOverload
    public init(
        _ title: some StringProtocol,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        content: @escaping (V) -> some StringProtocol
    ) where Label == Text, Content == Text {
        self.init(
            options, selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        ) {
            Text(title)
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content and the label are localized texts.
    ///
    /// - Parameters:
    ///   - title: the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - contentKey: the content generator that accepts a value.
    @_disfavoredOverload
    public init(
        _ title: some StringProtocol,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        contentKey: @escaping (V) -> LocalizedStringKey
    ) where Label == Text, Content == Text {
        self.init(
            options, selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            contentKey: contentKey
        ) {
            Text(title)
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content and the label are localized texts.
    ///
    /// - Parameters:
    ///   - titleKey: the `LocalizedStringKey` to look up the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - content: the content generator that accepts a value.
    @_disfavoredOverload
    public init(
        _ titleKey: LocalizedStringKey,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        content: @escaping (V) -> some StringProtocol
    ) where Label == Text, Content == Text {
        self.init(
            options, selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        ) {
            Text(titleKey)
        }
    }

    /// Initializes a ``LuminareSliderPicker`` where the content and the label are localized texts.
    ///
    /// - Parameters:
    ///   - titleKey: the `LocalizedStringKey` to look up the label text.
    ///   - options: the available options.
    ///   - selection: the binding of the selected value.
    ///   - contentKey: the content generator that accepts a value.
    public init(
        _ titleKey: LocalizedStringKey,
        _ options: [V], selection: Binding<V>,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        contentKey: @escaping (V) -> LocalizedStringKey
    ) where Label == Text, Content == Text {
        self.init(
            options, selection: selection,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            contentKey: contentKey
        ) {
            Text(titleKey)
        }
    }

    // MARK: Body

    public var body: some View {
        VStack(spacing: 4) {
            switch layout {
            case .regular:
                LuminareCompose {
                    textBoxView()
                        .fixedSize()
                } label: {
                    label()
                }

                sliderView()
                    .padding(.horizontal, horizontalPadding)
            case let .compact(textBoxWidth, moveTextBoxToLeadingOnDrag):
                if !moveTextBoxToLeadingOnDrag {
                    LuminareCompose {
                        HStack {
                            sliderView()

                            textBoxView()
                                .frame(width: textBoxWidth)
                                .fixedSize()
                        }
                        .frame(maxWidth: composeWidth * 0.7, alignment: .trailing)
                    } label: {
                        label()
                    }
                } else {
                    let isAlternativeTextBoxVisible = isSliderDebouncedHovering || isSliderEditing

                    LuminareCompose {
                        HStack {
                            sliderView()

                            if !isAlternativeTextBoxVisible {
                                textBoxView()
                                    .fixedSize()
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            }
                        }
                        .frame(maxWidth: isAlternativeTextBoxVisible ? nil : composeWidth * 0.7, alignment: .trailing)
                    } label: {
                        if isAlternativeTextBoxVisible {
                            textBoxView()
                                .frame(width: textBoxWidth)
                                .fixedSize()
                                .transition(.move(edge: .leading).combined(with: .opacity))
                        } else {
                            label()
                        }
                    }
                }
            }
        }
        .frame(minHeight: layout.controlSizeMinHeight)
        .animation(animation, value: selection)
        .animation(animation, value: isSliderHovering)
        .animation(animation, value: isSliderDebouncedHovering)
        .animation(animation, value: isSliderEditing)
        .booleanThrottleDebounced(isSliderHovering) { debouncedValue in
            isSliderDebouncedHovering = debouncedValue
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { newValue in
            composeWidth = newValue
        }
    }

    private var countsDown: Bool {
        options.firstIndex(of: selection)! > options.firstIndex(of: lastSelection)!
    }

    private func sliderView() -> some View {
        Slider(
            value: Binding<Double>(
                get: {
                    Double(options.firstIndex(where: { $0 == selection }) ?? 0)
                },
                set: { newIndex in
                    let newSelection = options[Int(newIndex)]
                    let didChange = newSelection != selection
                    selection = newSelection

                    guard didChange else { return }

                    NSHapticFeedbackManager.defaultPerformer.perform(
                        .alignment,
                        performanceTime: .drawCompleted
                    )
                }
            ),
            in: 0...Double(options.count - 1),
            step: 1
        ) { isEditing in
            handleEditingChanged(isEditing)
        }
        .onHover { isSliderHovering = $0 }
    }

    private func textBoxView() -> some View {
        content(selection)
            .contentTransition(.numericText(countsDown: countsDown))
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: .infinity)
            .padding(4)
            .padding(.horizontal, 4)
            .luminareSurface(style: .flat)
            .luminareCornerRadius(999)
            .clipShape(.capsule)
            .onChange(of: selection) { value in
                DispatchQueue.main.async {
                    lastSelection = value
                }
            }
    }

    private func handleEditingChanged(_ isEditing: Bool) {
        isSliderEditing = isEditing
        onEditingChanged(isEditing)

        if !isEditing {
            onEditingCommit()
        }
    }
}

// MARK: - Preview

@available(macOS 15.0, *)
#Preview(
    "LuminareSliderPicker",
    traits: .sizeThatFitsLayout
) {
    @Previewable @State var selection = 3

    LuminareSection {
        LuminareSliderPicker(
            Array(0...4),
            selection: $selection
        ) { value in
            Text("\(value) is Chosen")
                .monospaced()
        } label: {
            VStack(alignment: .leading) {
                Text("Slide to pick a value")

                Text("Composed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .luminareSliderPickerLayout(.regular)

        LuminareSliderPicker(
            Array(0...4),
            selection: $selection
        ) { value in
            Text("\(value) is Chosen")
                .monospaced()
        } label: {
            VStack(alignment: .leading) {
                Text("Slide to pick a value")

                Text("Composed, Compact")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .luminareSliderPickerLayout(.compact(textBoxWidth: 125))

        LuminareSliderPicker(
            Array(0...4),
            selection: $selection
        ) { value in
            Text("\(value) is Chosen")
                .monospaced()
        } label: {
            HStack(spacing: 6) {
                Text("With an info")
                LuminareToolTip(systemImage: "info.circle.fill", text: "Sunt in nisi do labore velit et culpa laborum cupidatat tempor.")
            }
        }

        LuminareSliderPicker(
            "With a sliding textbox",
            Array(0...4),
            selection: $selection
        ) { value in
            Text("\(value) is Chosen")
                .monospaced()
        }
        .luminareSliderPickerLayout(.compact(moveTextBoxToLeadingOnDrag: true))
    }
}
