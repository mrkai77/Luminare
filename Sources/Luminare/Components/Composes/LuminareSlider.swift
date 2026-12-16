//
//  LuminareSlider.swift
//  Luminare
//
//  Created by Kai Azim on 2024-04-02.
//

import SwiftUI

public enum LuminareSliderLayout: Equatable, Hashable, Identifiable, Codable, Sendable {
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

public extension LuminareSliderLayout {
    static var compact: Self { .compact() }
}

// MARK: - Slider (Compose)

public struct LuminareSlider<Label, Content, V, F>: View
    where Label: View, Content: View, V: Strideable & BinaryFloatingPoint, V.Stride: BinaryFloatingPoint,
    F: ParseableFormatStyle, F.FormatInput == V, F.FormatOutput == String {
    private enum FocusedField {
        case textbox
    }

    // MARK: Environments

    @Environment(\.luminareAnimation) private var animation
    @Environment(\.luminareAnimationFast) private var animationFast
    @Environment(\.luminareSectionHorizontalPadding) private var horizontalPadding
    @Environment(\.luminareSliderLayout) private var layout

    @FocusState private var focusedField: FocusedField?

    // MARK: Fields

    @Binding private var value: V
    @State private var text: String
    @State private var valueBeforeTextEditing: V?
    @State private var lastValue: V
    private let range: ClosedRange<V>
    private let sliderStep: V.Stride?
    private let showSliderTicks: Bool
    private let format: F
    private let clampsUpper: Bool, clampsLower: Bool
    private let onEditingChanged: (Bool) -> ()
    private let onEditingCommit: () -> ()

    @ViewBuilder private var content: (AnyView) -> Content, label: () -> Label

    @State private var isTextBoxVisible: Bool = false
    @State private var isSliderHovering: Bool = false
    @State private var isSliderDebouncedHovering: Bool = false
    @State private var isSliderEditing: Bool = false
    /// Where the thumb is during a drag that snaps on release, while `value` holds the nearest step.
    @State private var trackValue: V?


    private let id: UUID = .init()

    // MARK: Initializers

    public init(
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self._value = value
        self.text = format.format(value.wrappedValue)
        self.lastValue = value.wrappedValue
        self.range = range
        self.sliderStep = sliderStep
        self.showSliderTicks = showSliderTicks
        self.format = format
        self.clampsUpper = clampsUpper
        self.clampsLower = clampsLower
        self.onEditingChanged = onEditingChanged
        self.onEditingCommit = onEditingCommit

        self.content = content
        self.label = label
    }

    @_disfavoredOverload
    public init(
        _ title: some StringProtocol,
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content
    ) where Label == Text {
        self.init(
            value: value,
            in: range,
            sliderStep: sliderStep,
            showSliderTicks: showSliderTicks,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        ) {
            Text(title)
        }
    }

    public init(
        _ titleKey: LocalizedStringKey,
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content
    ) where Label == Text {
        self.init(
            value: value,
            in: range,
            sliderStep: sliderStep,
            showSliderTicks: showSliderTicks,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        ) {
            Text(titleKey)
        }
    }

    public init(
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder label: @escaping () -> Label
    ) where Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            value: value,
            in: range,
            sliderStep: sliderStep,
            showSliderTicks: showSliderTicks,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) { view in
            HStack(spacing: 2) {
                if let prefix {
                    prefix
                        .fontDesign(.monospaced)
                }

                view

                if let suffix {
                    suffix
                        .fontDesign(.monospaced)
                }
            }
        } label: {
            label()
        }
    }

    @_disfavoredOverload
    public init(
        _ title: some StringProtocol,
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {}
    ) where Label == Text, Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            value: value,
            in: range,
            sliderStep: sliderStep,
            showSliderTicks: showSliderTicks,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            prefix: prefix,
            suffix: suffix,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        ) {
            Text(title)
        }
    }

    public init(
        _ titleKey: LocalizedStringKey,
        value: Binding<V>,
        in range: ClosedRange<V>,
        sliderStep: V.Stride? = nil,
        showSliderTicks: Bool = true,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {}
    ) where Label == Text, Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            value: value,
            in: range,
            sliderStep: sliderStep,
            showSliderTicks: showSliderTicks,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            prefix: prefix,
            suffix: suffix,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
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
                    textBoxView(hugsText: true)
                } label: {
                    label()
                }

                sliderView()
                    .padding(.horizontal, horizontalPadding)
            case let .compact(textBoxWidth, moveTextBoxToLeadingOnDrag):
                if !moveTextBoxToLeadingOnDrag {
                    LuminareCompose(maxContentFraction: 0.7) {
                        HStack {
                            sliderView()

                            textBoxView()
                                .frame(width: textBoxWidth)
                                .fixedSize()
                        }
                    } label: {
                        label()
                    }
                } else {
                    let isAlternativeTextBoxVisible = isSliderDebouncedHovering || isSliderEditing

                    LuminareCompose(maxContentFraction: isAlternativeTextBoxVisible ? 1 : 0.7) {
                        HStack {
                            sliderView()

                            if !isAlternativeTextBoxVisible {
                                textBoxView()
                                    .frame(width: textBoxWidth)
                                    .fixedSize()
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            }
                        }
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
        .animation(animation, value: value)
        .animation(animation, value: isTextBoxVisible)
        .animation(animation, value: isSliderHovering)
        .animation(animation, value: isSliderDebouncedHovering)
        .animation(animation, value: isSliderEditing)
        .booleanThrottleDebounced(isSliderHovering) { debouncedValue in
            isSliderDebouncedHovering = debouncedValue
        }
        .onChange(of: value) { _ in // If value changes externally, reflect that internally
            // Don't reformat what's being typed
            if isTextBoxVisible, let typed = try? format.parseStrategy.parse(text), committable(typed) == value {
                return
            }
            text = format.format(value)
        }
    }

    private var countsDown: Bool {
        value < lastValue
    }

    /// The step passed to the slider track, which snaps while dragging and shows tick marks.
    private var trackStep: V.Stride? {
        showSliderTicks ? sliderStep : nil
    }

    @ViewBuilder private func sliderView() -> some View {
        let binding = Binding<V> {
            trackValue ?? value
        } set: { newValue in
            var newValue = newValue
            if !showSliderTicks, let sliderStep {
                trackValue = newValue
                newValue = newValue.snapped(to: sliderStep, in: range)
            }
            newValue = format.conformed(newValue)
            let didChange = newValue != value
            value = newValue
            isTextBoxVisible = false

            // Only ticks give a visible step to feel
            if trackStep != nil, didChange {
                NSHapticFeedbackManager.performSliderStep()
            }
        }

        Group {
            if let trackStep {
                Slider(
                    value: binding,
                    in: range,
                    step: trackStep
                ) { isEditing in
                    handleEditingChanged(isEditing)
                }
            } else {
                Slider(
                    value: binding,
                    in: range
                ) { isEditing in
                    handleEditingChanged(isEditing)
                }
            }
        }
        .onHover { isSliderHovering = $0 }
    }

    private func textBoxView(hugsText: Bool = false) -> some View {
        ZStack {
            if isTextBoxVisible {
                // Leading-aligned: AppKit's field editor never shrinks, which pushes trailing-aligned text out of view
                let textFieldView = Text(text)
                    .lineLimit(1)
                    .hidden()
                    .overlay(alignment: .trailing) {
                        TextField(text: $text) {
                            EmptyView()
                        }
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .focused($focusedField, equals: .textbox)
                        .onSubmit(commit)
                        .onExitCommand(perform: discard)
                        .onChange(of: focusedField == .textbox) {
                            if !$0 {
                                commit()
                            }
                        }
                    }
                    .fontDesign(.monospaced)

                content(.init(textFieldView))
            } else {
                let textView = Text(format.format(value))
                    .contentTransition(.numericText(countsDown: countsDown))
                    .multilineTextAlignment(.trailing)
                    .fontDesign(.monospaced)

                Button {
                    withAnimation(animationFast) {
                        isTextBoxVisible.toggle()
                        focusedField = .textbox
                    }
                } label: {
                    content(.init(textView))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: hugsText ? nil : .infinity)
        .padding(4)
        .padding(.horizontal, 4)
        .luminareSurface(isPressed: isTextBoxVisible, style: .flat)
        .luminareCornerRadius(999)
        .clipShape(.capsule)
        .onChange(of: isTextBoxVisible) { _ in
            if isTextBoxVisible {
                valueBeforeTextEditing = value
                addEventMonitor()
            } else {
                valueBeforeTextEditing = nil
                removeEventMonitor()
            }

            // A drag that closes the box ends its own session on release
            guard !isSliderEditing else { return }
            onEditingChanged(isTextBoxVisible)
            if !isTextBoxVisible {
                onEditingCommit()
            }
        }
        .onChange(of: text) { _ in
            guard isTextBoxVisible, let parsed = try? format.parseStrategy.parse(text) else { return }
            value = committable(parsed)
        }
        .onDisappear {
            removeEventMonitor()

            if isTextBoxVisible, !isSliderEditing {
                onEditingChanged(false)
                onEditingCommit()
            }
        }
        .onChange(of: value) { value in
            DispatchQueue.main.async {
                lastValue = value
            }
        }
    }

    // MARK: Functions

    /// Clamps a value according to `clampsLower` and `clampsUpper`, then conforms it to `format`.
    private func committable(_ newValue: V) -> V {
        let clamped = if clampsLower, clampsUpper {
            newValue.clamped(to: range)
        } else if clampsLower {
            max(range.lowerBound, newValue)
        } else if clampsUpper {
            min(range.upperBound, newValue)
        } else {
            newValue
        }

        return format.conformed(clamped)
    }

    private func commit() {
        if let parsed = try? format.parseStrategy.parse(text) {
            value = committable(parsed)
        }
        text = format.format(value)

        withAnimation(animationFast) {
            isTextBoxVisible = false
        }
    }
    
    private func discard() {
        if let valueBeforeTextEditing {
            value = valueBeforeTextEditing
        }
        text = format.format(value)
        
        withAnimation(animationFast) {
            isTextBoxVisible = false
        }
    }

    private func handleEditingChanged(_ isEditing: Bool) {
        isSliderEditing = isEditing

        if !isEditing {
            trackValue = nil
        }

        onEditingChanged(isEditing)

        if !isEditing {
            onEditingCommit()
        }
    }

    func addEventMonitor() {
        EventMonitorManager.shared.addLocalMonitor(
            for: id,
            matching: .keyDown
        ) { event in
            let downArrow: CGKeyCode = 0x7D
            let upArrow: CGKeyCode = 0x7E

            guard event.keyCode == downArrow || event.keyCode == upArrow else {
                return event
            }

            let isShiftDown = event.modifierFlags.contains(.shift) // x10
            let isOptionDown = event.modifierFlags.contains(.option) // x0.1
            let acceleration: V = if isShiftDown, isOptionDown {
                1
            } else if isShiftDown {
                10
            } else if isOptionDown {
                0.1
            } else {
                1
            }
            let step = V(sliderStep ?? 1) * acceleration
            let direction: V = event.keyCode == upArrow ? 1 : -1

            value = committable(value + direction * step)

            return nil
        }
    }

    func removeEventMonitor() {
        EventMonitorManager.shared.removeMonitor(for: id)
    }
}

// MARK: - Deprecated Initializers

@available(*, deprecated, message: "Use `sliderStep:` and `showSliderTicks:` instead.")
public extension LuminareSlider {
    init(
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.init(
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content,
            label: label
        )
    }

    @_disfavoredOverload
    init(
        _ title: some StringProtocol,
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content
    ) where Label == Text {
        self.init(
            title,
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        )
    }

    init(
        _ titleKey: LocalizedStringKey,
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder content: @escaping (AnyView) -> Content
    ) where Label == Text {
        self.init(
            titleKey,
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            content: content
        )
    }

    init(
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {},
        @ViewBuilder label: @escaping () -> Label
    ) where Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            prefix: prefix,
            suffix: suffix,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit,
            label: label
        )
    }

    @_disfavoredOverload
    init(
        _ title: some StringProtocol,
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {}
    ) where Label == Text, Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            title,
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            prefix: prefix,
            suffix: suffix,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        )
    }

    init(
        _ titleKey: LocalizedStringKey,
        value: Binding<V>,
        in range: ClosedRange<V>,
        step: V.Stride?,
        format: F,
        clampsUpper: Bool = true,
        clampsLower: Bool = true,
        prefix: Text? = nil,
        suffix: Text? = nil,
        onEditingChanged: @escaping (Bool) -> () = { _ in },
        onEditingCommit: @escaping () -> () = {}
    ) where Label == Text, Content == HStack<TupleView<(Text?, AnyView, Text?)>> {
        self.init(
            titleKey,
            value: value,
            in: range,
            sliderStep: step,
            showSliderTicks: true,
            format: format,
            clampsUpper: clampsUpper,
            clampsLower: clampsLower,
            prefix: prefix,
            suffix: suffix,
            onEditingChanged: onEditingChanged,
            onEditingCommit: onEditingCommit
        )
    }
}

// MARK: - Value Conformance

extension ParseableFormatStyle where FormatOutput == String {
    /// Formats a value and parses it back, so it carries exactly the precision the format displays.
    /// Falls back to the original value if it can't be parsed.
    func conformed(_ value: FormatInput) -> FormatInput {
        (try? parseStrategy.parse(format(value))) ?? value
    }
}

extension Strideable where Stride: BinaryFloatingPoint {
    /// Snaps the value to the nearest multiple of `step` from the range's lower bound, staying within the range.
    func snapped(to step: Stride, in range: ClosedRange<Self>) -> Self {
        let steps = (range.lowerBound.distance(to: self) / step).rounded()
        return range.lowerBound.advanced(by: steps * step).clamped(to: range)
    }
}

// MARK: - Preview

@available(macOS 15.0, *)
#Preview(
    "LuminareSlider",
    traits: .sizeThatFitsLayout
) {
    @Previewable @State var value: Double = 42

    LuminareSection {
        LuminareSlider(
            value: $value,
            in: 0...128,
            format: .number.precision(.fractionLength(0...3)),
            prefix: Text("#")
        ) {
            VStack(alignment: .leading) {
                Text("Slide to stride")

                Text("Composed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }

        LuminareSlider(
            "2 Decimal Places",
            value: $value,
            in: 0...128,
            format: .number.precision(.fractionLength(0...2)),
            prefix: Text("#")
        )
        .luminareSliderLayout(.compact(textBoxWidth: 100))

        LuminareSlider(
            value: $value,
            in: 0...128,
            format: .number.precision(.fractionLength(0...3)),
            prefix: Text("#")
        ) {
            HStack(spacing: 6) {
                Text("With an info")
                LuminareToolTip(systemImage: "info.circle.fill", text: "Incididunt Lorem pariatur eiusmod laboris laboris.")
            }
        }

        LuminareSlider(
            "Stepped with ticks",
            value: $value,
            in: 0...128,
            sliderStep: 8,
            format: .number.precision(.fractionLength(0...2)),
            prefix: Text("#")
        )

        LuminareSlider(
            "Snaps to whole numbers on release",
            value: $value,
            in: 0...128,
            sliderStep: 1,
            showSliderTicks: false,
            format: .number.precision(.fractionLength(0...2)),
            prefix: Text("#")
        )
        .luminareSliderLayout(.compact(textBoxWidth: 100))

        LuminareSlider(
            "With a sliding textbox",
            value: $value,
            in: 0...128,
            format: .number.precision(.fractionLength(0...2)),
            prefix: Text("#")
        )
        .luminareSliderLayout(.compact(textBoxWidth: 100, moveTextBoxToLeadingOnDrag: true))
    }
}
