//
//  LuminareToolTip.swift
//  Luminare
//
//  Created by Kai Azim on 2024-06-02.
//

import AppKit
import SwiftUI

/// What shows a ``LuminareToolTip``.
public enum LuminareToolTipTrigger {
    /// Resting the pointer on the label for `showDelay` shows the tool tip,
    /// and it hides as soon as the pointer leaves both the label and the tool tip.
    case hover(showDelay: TimeInterval = 0.25)

    /// Clicking the label shows the tool tip, and clicking it again or anywhere else hides it.
    /// For tool tips with something to interact with, such as a button, which hovering would close before it's reached.
    case click

    /// Force touching the label shows the tool tip, which stays open once the press passes its second stage.
    case forceTouch(
        threshold: CGFloat = 0.5,
        onGesture: ((_ gesture: ForceTouchGesture, _ recognized: Bool) -> ())? = nil
    )

    public static var hover: Self {
        .hover()
    }

    public static var forceTouch: Self {
        .forceTouch()
    }
}

/// A label that shows `content` in a popover.
///
/// The label is drawn in the secondary style, and brightens while the pointer is on it.
public struct LuminareToolTip<Content: View, Label: View>: View {
    // MARK: Environments

    @Environment(\.luminareAnimationFast) private var animationFast

    // MARK: Fields

    private let arrowEdge: Edge?
    private let trigger: LuminareToolTipTrigger
    @ViewBuilder private let content: () -> Content
    @ViewBuilder private let label: () -> Label

    /// Space around the tool tip's content, inside the popover. A prompt lays itself out.
    private var contentPadding: CGFloat {
        Content.self == LuminareToolTipPrompt.self ? 0 : 12
    }

    /// The widest a popover gets, so long text wraps instead of stretching it
    private let maxWidth: CGFloat = 300

    @State private var isPresented = false
    @State private var isLabelHovered = false
    @State private var pendingPresentation: Task<(), Never>?
    @State private var pointerTracking: Task<(), Never>?
    /// When the popover last closed, so a click on the label that closed it doesn't open it again
    @State private var lastDismissal: Date?
    @State private var anchors = ToolTipAnchors()

    @State private var forceTouchGesture: ForceTouchGesture = .inactive
    @State private var forceTouchRecognized = false
    @State private var forceTouchProgress: CGFloat = 0

    // MARK: Initializers

    /// - Parameters:
    ///   - arrowEdge: the edge of the label the popover's arrow points at, or `nil` to let the system choose.
    ///   - trigger: what shows the tool tip.
    ///   - content: the tool tip, which is padded inside the popover.
    ///   - label: what the tool tip explains.
    public init(
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.arrowEdge = arrowEdge
        self.trigger = trigger
        self.content = content
        self.label = label
    }

    // MARK: Body

    public var body: some View {
        triggeringLabel
            .popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
                popoverContent
            }
            .animation(animationFast, value: isHighlighted)
            .onChange(of: isPresented) { isPresented in
                if isPresented {
                    trackPointer()
                } else {
                    pointerTracking?.cancel()
                    lastDismissal = .now
                }
            }
            .onDisappear {
                pendingPresentation?.cancel()
                pointerTracking?.cancel()
            }
    }

    /// Only the label is colored, so the tool tip keeps its own style
    private var coloredLabel: some View {
        label()
            .foregroundStyle(isHighlighted ? .primary : .secondary)
    }

    @ViewBuilder private var triggeringLabel: some View {
        switch trigger {
        case .hover:
            coloredLabel
                .contentShape(.rect)
                .onHover { isHovering in
                    isLabelHovered = isHovering
                    updatePresentation()
                }
                .background(ViewReader { anchors.label = $0 })
        case .click:
            Button(action: toggleFromClick) {
                label()
            }
            .buttonStyle(ToolTipLabelButtonStyle(isPresented: isPresented, animation: animationFast))
        case let .forceTouch(threshold, onGesture):
            coloredLabel
                .modifier(ForceTouchModifier(threshold: threshold, gesture: $forceTouchGesture))
                .onChange(of: forceTouchGesture) { gesture in
                    handleForceTouch(gesture)
                    onGesture?(gesture, forceTouchRecognized)
                }
        }
    }

    private var popoverContent: some View {
        WrappingToWidth(maxWidth: maxWidth - contentPadding * 2) {
            switch trigger {
            case .hover, .click:
                content()
            case .forceTouch:
                content()
                    .opacity(normalizedForceTouchProgress)
                    .scaleEffect(forceTouchRecognized ? 1.1 : 1, anchor: .center)
                    .animation(.bouncy, value: forceTouchRecognized)
            }
        }
        .padding(contentPadding)
        .multilineTextAlignment(.center)
        .fontWeight(.regular)
        .background(ViewReader { anchors.content = $0 })
    }

    /// Hover tool tips brighten under the pointer. Click tool tips color themselves through ``ToolTipLabelButtonStyle``.
    private var isHighlighted: Bool {
        switch trigger {
        case .hover: isLabelHovered
        case .click, .forceTouch: false
        }
    }

    // MARK: Click

    private func toggleFromClick() {
        // Clicking the label of an open popover closes it on mouse down, then delivers the click here.
        // Without this, the popover would open again right after closing.
        if !isPresented, let lastDismissal, Date.now.timeIntervalSince(lastDismissal) < 0.3 {
            return
        }

        isPresented.toggle()
    }

    // MARK: Hover

    /// Shows the tool tip once the pointer rests on the label.
    /// Once it's shown, ``trackPointer()`` decides when it hides.
    private func updatePresentation() {
        guard case let .hover(showDelay) = trigger else {
            return
        }

        pendingPresentation?.cancel()
        pendingPresentation = nil

        guard isLabelHovered, !isPresented else {
            return
        }

        pendingPresentation = Task { @MainActor in
            try? await Task.sleep(for: .seconds(showDelay))

            guard !Task.isCancelled else {
                return
            }

            isPresented = true
        }
    }

    /// Hides the tool tip as soon as the pointer leaves the label, the popover and the space between them.
    /// Watching the pointer, rather than hover on each, lets it cross from the label to the popover without the tool tip closing on the way.
    private func trackPointer() {
        guard case .hover = trigger else {
            return
        }

        pointerTracking?.cancel()
        pointerTracking = Task { @MainActor in
            while !Task.isCancelled {
                if let area = anchors.hoverArea, !area.contains(NSEvent.mouseLocation) {
                    isPresented = false
                    return
                }

                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    // MARK: Force Touch

    private var normalizedForceTouchProgress: CGFloat {
        guard case let .forceTouch(threshold, _) = trigger else {
            return 0
        }

        return max(0, (forceTouchProgress - threshold) / (1 - threshold))
    }

    private func handleForceTouch(_ gesture: ForceTouchGesture) {
        switch gesture {
        case .inactive:
            isPresented = forceTouchRecognized
            forceTouchRecognized = false
        case let .active(event):
            isPresented = true

            if event.stage == 1, !forceTouchRecognized {
                forceTouchProgress = event.pressure
            }

            if event.stage == 2 {
                forceTouchRecognized = true
                forceTouchProgress = 1
            }
        }
    }
}

// MARK: - Click Label

/// The label of a click tool tip: secondary, and primary while it's pressed or its tool tip is open
private struct ToolTipLabelButtonStyle: ButtonStyle {
    let isPresented: Bool
    let animation: Animation

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = configuration.isPressed || isPresented

        configuration.label
            .foregroundStyle(isHighlighted ? .primary : .secondary)
            .contentShape(.rect)
            .animation(animation, value: isHighlighted)
    }
}

// MARK: - Pointer Tracking

/// The views a tool tip's hover area is made from, held weakly so it never keeps them alive
@MainActor
private final class ToolTipAnchors {
    weak var label: NSView?
    weak var content: NSView?

    /// The label, the popover and the space between them, in screen coordinates
    var hoverArea: CGRect? {
        guard let labelFrame = label?.screenFrame else {
            return nil
        }

        // The popover's window includes its arrow, which reaches toward the label
        guard let popoverFrame = content?.window?.frame else {
            return labelFrame
        }

        return labelFrame.union(popoverFrame)
    }
}

private extension NSView {
    var screenFrame: CGRect? {
        window?.convertToScreen(convert(bounds, to: nil))
    }
}

/// Hands back the AppKit view behind a SwiftUI view, to find where it is on screen
private struct ViewReader: NSViewRepresentable {
    let onResolve: (NSView) -> ()

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        onResolve(view)
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        onResolve(view)
    }
}

/// Offers its content at most `maxWidth`, so text wraps onto more lines instead of growing wider,
/// while shorter content stays as narrow as it needs to be
private struct WrappingToWidth: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = min(proposal.width ?? maxWidth, maxWidth)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

// MARK: - Image Labels

public extension LuminareToolTip where Label == Image {
    /// A tool tip shown from an image, such as an info icon.
    init(
        image: Image,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(arrowEdge: arrowEdge, trigger: trigger, content: content) {
            image
        }
    }

    /// A tool tip shown from an SF Symbol, such as `info.circle.fill`.
    init(
        systemImage name: String,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(image: Image(systemName: name), arrowEdge: arrowEdge, trigger: trigger, content: content)
    }
}

// MARK: - Text

public extension LuminareToolTip where Content == Text, Label == Image {
    /// A tool tip that shows `text` from an image.
    init(
        image: Image,
        text: Text,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: image, arrowEdge: arrowEdge, trigger: trigger) {
            text
        }
    }

    /// A tool tip that shows localized text from an image.
    init(
        image: Image,
        text: LocalizedStringKey,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: image, text: Text(text), arrowEdge: arrowEdge, trigger: trigger)
    }

    /// A tool tip that shows a string from an image, without localizing it.
    @_disfavoredOverload
    init(
        image: Image,
        text: some StringProtocol,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: image, text: Text(text), arrowEdge: arrowEdge, trigger: trigger)
    }

    /// A tool tip that shows `text` from an SF Symbol.
    init(
        systemImage name: String,
        text: Text,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: Image(systemName: name), text: text, arrowEdge: arrowEdge, trigger: trigger)
    }

    /// A tool tip that shows localized text from an SF Symbol.
    init(
        systemImage name: String,
        text: LocalizedStringKey,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: Image(systemName: name), text: Text(text), arrowEdge: arrowEdge, trigger: trigger)
    }

    /// A tool tip that shows a string from an SF Symbol, without localizing it.
    @_disfavoredOverload
    init(
        systemImage name: String,
        text: some StringProtocol,
        arrowEdge: Edge? = nil,
        trigger: LuminareToolTipTrigger = .hover
    ) {
        self.init(image: Image(systemName: name), text: Text(text), arrowEdge: arrowEdge, trigger: trigger)
    }
}

// MARK: - Prompt

/// A message with a button below it, laid out like a system permission prompt, for a tool tip that offers an action.
public struct LuminareToolTipPrompt: View {
    private let text: Text
    private let buttonTitle: Text
    private let action: () -> ()

    /// Matches a system prompt: 18 points around 196 points of content, with 16 between the message and the button
    private let width: CGFloat = 196
    private let padding: CGFloat = 18
    private let spacing: CGFloat = 16
    private let buttonCornerRadius: CGFloat = 12

    public init(_ text: Text, buttonTitle: Text, action: @escaping () -> ()) {
        self.text = text
        self.buttonTitle = buttonTitle
        self.action = action
    }

    public init(_ text: LocalizedStringKey, buttonTitle: LocalizedStringKey, action: @escaping () -> ()) {
        self.init(Text(text), buttonTitle: Text(buttonTitle), action: action)
    }

    public var body: some View {
        VStack(spacing: spacing) {
            text
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            button
        }
        .frame(width: width)
        .padding(padding)
    }

    @ViewBuilder private var button: some View {
        let button = Button(action: action) {
            buttonTitle
                .frame(maxWidth: .infinity)
        }

        if #available(macOS 26.0, *) {
            button
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: buttonCornerRadius))
                .controlSize(.extraLarge)
                // A plain glass button, rather than one in the app's accent color
                .tint(nil)
        } else {
            button
                .buttonStyle(.luminare)
                .luminareCornerRadius(buttonCornerRadius)
                .frame(height: 36)
        }
    }
}

public extension LuminareToolTip where Content == LuminareToolTipPrompt, Label == Image {
    /// A tool tip from an SF Symbol that explains something and offers an action for it.
    init(
        systemImage name: String,
        text: Text,
        buttonTitle: Text,
        arrowEdge: Edge? = nil,
        action: @escaping () -> ()
    ) {
        // A prompt has a button to reach, so it opens on click rather than on hover
        self.init(image: Image(systemName: name), arrowEdge: arrowEdge, trigger: .click) {
            LuminareToolTipPrompt(text, buttonTitle: buttonTitle, action: action)
        }
    }

    /// A tool tip from an SF Symbol that explains something and offers an action for it.
    init(
        systemImage name: String,
        text: LocalizedStringKey,
        buttonTitle: LocalizedStringKey,
        arrowEdge: Edge? = nil,
        action: @escaping () -> ()
    ) {
        self.init(systemImage: name, text: Text(text), buttonTitle: Text(buttonTitle), arrowEdge: arrowEdge, action: action)
    }
}

// MARK: - Previews

private struct ForceTouchToolTipPreview: View {
    @State private var gesture: ForceTouchGesture = .inactive
    @State private var recognized = false

    var body: some View {
        LuminareToolTip(
            arrowEdge: .bottom,
            trigger: .forceTouch { gesture, recognized in
                self.gesture = gesture
                self.recognized = recognized
            }
        ) {
            Group {
                switch gesture {
                case let .active(event) where event.stage == 1 && !recognized:
                    ProgressView(value: event.pressure)
                default:
                    Text("**Think different.**")
                }
            }
            .frame(width: 200)
        } label: {
            Text("Pops to bottom *on force touch*")
        }
    }
}

#Preview {
    LuminareSection {
        LuminareCompose {} label: {
            LuminareToolTip {
                Text("Here's to the *crazy* ones.")
            } label: {
                Text("Pops *on hover*")
            }
        }

        LuminareCompose {} label: {
            LuminareToolTip(systemImage: "info.circle.fill", text: "The **misfits.** The ~rebels.~", arrowEdge: .top)
        }

        LuminareCompose {} label: {
            HStack(spacing: 6) {
                Text("Explained by an info icon")

                LuminareToolTip(systemImage: "info.circle.fill", arrowEdge: .top) {
                    VStack(alignment: .leading) {
                        Text("The round pegs in the square holes.")
                        Text("The ones **who see things differently.**")
                    }
                }
            }
        }

        LuminareCompose {} label: {
            HStack(spacing: 6) {
                Text("Wraps long text")

                LuminareToolTip(
                    systemImage: "info.circle.fill",
                    text: "Here's to the crazy ones. The misfits. The rebels. The troublemakers. The round pegs in the square holes."
                )
            }
        }

        LuminareCompose {} label: {
            HStack(spacing: 6) {
                Text("Offers an action")

                LuminareToolTip(
                    systemImage: "info.circle.fill",
                    text: "Luminare needs your permission to capture your audio.",
                    buttonTitle: "Ask Permission",
                    arrowEdge: .top
                ) {}
            }
        }

        LuminareCompose {} label: {
            ForceTouchToolTipPreview()
        }
    }
    .padding()
}
