//
//  LuminareList.swift
//  Luminare
//
//  Created by Kai Azim on 2024-04-13.
//

import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect

// MARK: - List

/// A stylized list.
public struct LuminareList<ContentA, ContentB, V, ID>: View
    where ContentA: View, ContentB: View, V: Hashable, ID: Hashable {
    // MARK: Environments

    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.luminareClickedOutside) private var luminareClickedOutside
    @Environment(\.luminareTintColor) private var tintColor
    @Environment(\.luminareAnimation) private var animation
    @Environment(\.luminareContentMarginsTop) private var contentMarginsTop
    @Environment(\.luminareContentMarginsLeading) private var contentMarginsLeading
    @Environment(\.luminareContentMarginsBottom) private var contentMarginsBottom
    @Environment(\.luminareContentMarginsTrailing) private var contentMarginsTrailing
    @Environment(\.luminareListItemHeight) private var itemHeight
    @Environment(\.luminareListFixedHeightUntil) private var fixedHeight

    // MARK: Fields

    @Binding private var items: [V]
    @Binding private var selection: Set<V>
    @State private var internalSelection: Set<V>
    private let keyPath: KeyPath<V, ID>

    @ViewBuilder private var content: (Binding<V>) -> ContentA,
                             emptyView: () -> ContentB

    @State private var animateSelection = true
    @State private var hasPendingKeyboardSelectionChange = false
    @State private var keyboardMonitorID: UUID = .init()
    @State private var scrollViewReference = WeakScrollViewReference()

    // MARK: Initializers

    /// Initializes a ``LuminareList``.
    ///
    /// - Parameters:
    ///   - items: the binding of the listed items.
    ///   - selection: the binding of the set of selected items.
    ///   - content: the content generator that accepts a value binding.
    ///   - emptyView: the view to display when nothing is inside the list.
    public init(
        items: Binding<[V]>,
        selection: Binding<Set<V>>, id keyPath: KeyPath<V, ID>,
        @ViewBuilder content: @escaping (Binding<V>) -> ContentA,
        @ViewBuilder emptyView: @escaping () -> ContentB
    ) {
        self._items = items
        self._selection = selection
        self._internalSelection = State(initialValue: selection.wrappedValue)
        self.keyPath = keyPath
        self.content = content
        self.emptyView = emptyView
    }

    /// Initializes a ``LuminareList`` that displays literally nothing when nothing is inside the list.
    ///
    /// - Parameters:
    ///   - items: the binding of the listed items.
    ///   - selection: the binding of the set of selected items.
    ///   - content: the content generator that accepts a value binding.
    public init(
        items: Binding<[V]>,
        selection: Binding<Set<V>>, id keyPath: KeyPath<V, ID>,
        @ViewBuilder content: @escaping (Binding<V>) -> ContentA
    ) where ContentB == EmptyView {
        self.init(
            items: items,
            selection: selection, id: keyPath,
            content: content
        ) {
            EmptyView()
        }
    }

    // MARK: Body

    public var body: some View {
        Group {
            if items.isEmpty {
                emptyView()
            } else {
                List(selection: $internalSelection) {
                    if contentMarginsTop > 0 {
                        Spacer()
                            .frame(height: contentMarginsTop)
                    }

                    ForEach($items, id: keyPath, content: listItem)
                        .onMove { indices, newOffset in
                            withAnimation(animation) {
                                items.move(
                                    fromOffsets: indices,
                                    toOffset: newOffset
                                )
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(.init())
                        .padding(.horizontal, -10)
                        .padding(.leading, contentMarginsLeading)
                        .padding(.trailing, contentMarginsTrailing)

                    if contentMarginsBottom > 0 {
                        Spacer()
                            .frame(height: contentMarginsBottom)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDisabled(hasFixedHeight)
                .introspect(.list, on: .macOS(.v13...)) { tableView in
                    tableView.selectionHighlightStyle = .none
                    scrollViewReference.view = tableView.enclosingScrollView
                }
                .frame(height: fixedHeight.map { min(totalHeight, $0) }, alignment: .top)
            }
        }
        // Only adding, removing and reordering rows animate; edits to a row's contents update in place
        .animation(animation, value: items.map { $0[keyPath: keyPath] })
        // Scrolling stops once the rows fit, so removing rows while scrolled down would leave them offset
        .onChange(of: hasFixedHeight) { fits in
            guard fits, let scrollView = scrollViewReference.view else { return }
            let top = NSPoint(x: 0, y: -scrollView.contentInsets.top)
            NSAnimationContext.runAnimationGroup { _ in
                scrollView.contentView.animator().setBoundsOrigin(top)
            }
        }
        .onChange(of: luminareClickedOutside) { _ in
            setSelection([])
        }
        .onChange(of: items) { _ in
            guard !items.isEmpty else {
                setSelection([])
                return
            }

            // Matched by ID, so editing a selected item keeps it selected
            let selectedIDs = Set(internalSelection.map { $0[keyPath: keyPath] })
            setSelection(Set(items.filter { selectedIDs.contains($0[keyPath: keyPath]) }))
        }
        .onChange(of: selection) { newValue in
            guard internalSelection != newValue else { return }
            internalSelection = newValue
        }
        .onChange(of: internalSelection) { newValue in
            if hasPendingKeyboardSelectionChange {
                hasPendingKeyboardSelectionChange = false

                DispatchQueue.main.async {
                    animateSelection = true
                }
            }

            guard selection != newValue else { return }
            DispatchQueue.main.async {
                guard selection != newValue else { return }
                selection = newValue
            }
        }
        .onAppear {
            addKeyboardSelectionMonitor()
        }
        .onDisappear {
            removeKeyboardSelectionMonitor()
        }
        .onExitCommand {
            setSelection([])
        }
        .luminareTint(overridingWith: appearsActive ? tintColor : .disabledControlTextColor)
        // Rows reach the section's edges. The empty view keeps the section's padding.
        .luminareSectionDisableInnerPadding(!items.isEmpty)
    }

    private func listItem(for item: Binding<V>) -> some View {
        let isDisabled = isDisabled(item.wrappedValue)

        return LuminareListItem(
            items: $items,
            selection: $internalSelection,
            item: item,
            itemValue: item.wrappedValue,
            animateSelection: animateSelection,
            content: content
        )
        .disabled(isDisabled)
        .animation(animation, value: isDisabled)
    }

    private var totalHeight: CGFloat {
        let margins = contentMarginsTop + contentMarginsBottom
        return CGFloat(max(1, items.count)) * itemHeight + margins
    }

    private var hasFixedHeight: Bool {
        guard let fixedHeight else { return false }
        return totalHeight <= fixedHeight
    }

    // MARK: Functions

    private func isDisabled(_ element: V) -> Bool {
        (element as? LuminareSelectionData)?.isSelectable == false
    }

    private func setSelection(_ newValue: Set<V>) {
        guard internalSelection != newValue else { return }
        internalSelection = newValue
    }

    private func addKeyboardSelectionMonitor() {
        EventMonitorManager.shared.addLocalMonitor(
            for: keyboardMonitorID,
            matching: .keyDown
        ) { event in
            let selectionKeyCodes: Set<UInt16> = [
                0x7E, // up arrow
                0x7D, // down arrow
                0x74, // page up
                0x79, // page down
                0x73, // home
                0x77 // end
            ]

            guard selectionKeyCodes.contains(event.keyCode) else {
                return event
            }

            animateSelection = false
            hasPendingKeyboardSelectionChange = true

            DispatchQueue.main.async {
                if hasPendingKeyboardSelectionChange {
                    hasPendingKeyboardSelectionChange = false
                    animateSelection = true
                }
            }

            return event
        }
    }

    private func removeKeyboardSelectionMonitor() {
        EventMonitorManager.shared.removeMonitor(for: keyboardMonitorID)
    }
}

// MARK: - List Item

public struct LuminareListItem<Content, V>: View
    where Content: View, V: Hashable {
    // MARK: Environments

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.luminareAnimationFast) private var animationFast
    @Environment(\.luminareCornerRadii) private var cornerRadii
    @Environment(\.luminareHasDividers) private var hasDividers
    @Environment(\.luminareListItemCornerRadii) private var itemCornerRadii
    @Environment(\.luminareListItemHeight) private var itemHeight
    @Environment(\.luminareListItemHighlightOnHover) private var highlightOnHover
    @Environment(\.luminareTopLeadingRounded) private var topLeadingRounded
    @Environment(\.luminareTopTrailingRounded) private var topTrailingRounded
    @Environment(\.luminareBottomLeadingRounded) private var bottomLeadingRounded
    @Environment(\.luminareBottomTrailingRounded) private var bottomTrailingRounded

    // MARK: Fields

    @Binding var items: [V]
    @Binding var selection: Set<V>
    @Binding var item: V
    let itemValue: V
    let animateSelection: Bool
    @ViewBuilder var content: (Binding<V>) -> Content

    @State private var isHovering = false

    private let maxLineWidth: CGFloat = 1.5
    @State private var displayedSelectionPart: SelectionPart = .none

    private let maxTintOpacity: CGFloat = 0.15

    init(
        items: Binding<[V]>,
        selection: Binding<Set<V>>,
        item: Binding<V>,
        itemValue: V,
        animateSelection: Bool,
        @ViewBuilder content: @escaping (Binding<V>) -> Content
    ) {
        self._items = items
        self._selection = selection
        self._item = item
        self.itemValue = itemValue
        self.animateSelection = animateSelection
        self.content = content
    }

    // MARK: Body

    public var body: some View {
        ZStack {
            Color.clear

            content($item)
                .environment(\.luminareItemBeingHovered, isHovering)
                .foregroundStyle(isEnabled ? .primary : .secondary)
        }
        .frame(height: itemHeight)
        .contentShape(Rectangle())
        .tag(itemValue)
        .background {
            if hasDividers, !isLast {
                VStack {
                    Spacer()

                    Divider()
                }
                .padding(.trailing, -1)
            }

            if isEnabled {
                ZStack {
                    itemBorder()
                        .animation(animateSelection ? animationFast : nil, value: isInSelection)

                    itemBackground()
                }
                .padding(.horizontal, 1)
                .padding(.leading, 1) // it's nuanced
            }
        }
        .onHover { isHovering = $0 }
        .onChange(of: selection) { _ in
            guard isEnabled else { return }
            updateDisplayedSelectionPart()
        }
        .onAppear {
            updateDisplayedSelectionPart()
            isHovering = false
        }
    }

    private var isFirst: Bool {
        guard !items.isEmpty else { return false }
        return itemValue == items.first
    }

    private var isLast: Bool {
        guard !items.isEmpty else { return false }
        return itemValue == items.last
    }

    private var isInSelection: Bool {
        guard !items.isEmpty else { return false }
        return selection.contains(itemValue)
    }

    private var isFirstInSelection: Bool {
        guard !items.isEmpty else { return false }
        if let firstIndex = items.firstIndex(of: itemValue), firstIndex > 0 {
            return !selection.contains(items[firstIndex - 1])
        } else {
            return isFirst
        }
    }

    private var isLastInSelection: Bool {
        guard !items.isEmpty else { return false }
        if let firstIndex = items.firstIndex(of: itemValue), firstIndex < items.count - 1 {
            return !selection.contains(items[firstIndex + 1])
        } else {
            return isLast
        }
    }

    private var itemBackgroundShape: UnevenRoundedRectangle {
        let topCornerRadii =
            if isInSelection {
                isFirstInSelection ? itemCornerRadii : .zero
            } else {
                itemCornerRadii
            }
        let bottomCornerRadii =
            if isInSelection {
                isLastInSelection ? itemCornerRadii : .zero
            } else {
                itemCornerRadii
            }

        return .init(
            topLeadingRadius: isFirst && topLeadingRounded
                ? cornerRadii.topLeading : topCornerRadii.topLeading,
            bottomLeadingRadius: isLast && bottomLeadingRounded
                ? cornerRadii.bottomLeading : bottomCornerRadii.bottomLeading,
            bottomTrailingRadius: isLast && bottomTrailingRounded
                ? cornerRadii.bottomTrailing : bottomCornerRadii.bottomTrailing,
            topTrailingRadius: isFirst && topTrailingRounded
                ? cornerRadii.topTrailing : topCornerRadii.topTrailing
        )
    }

    private func itemBackground() -> some View {
        ZStack {
            Rectangle()
                .foregroundStyle(.tint)
                .opacity(isInSelection ? maxTintOpacity : .zero)

            if highlightOnHover, isHovering {
                Rectangle()
                    .foregroundStyle(.quaternary.opacity(0.7))
            }
        }
        .clipShape(itemBackgroundShape)
    }

    private func itemBorder() -> some View {
        ZStack {
            singleSelectionPart()
                .opacity(borderOpacity(for: .single))

            firstItemPart()
                .opacity(borderOpacity(for: .first))

            lastItemPart()
                .opacity(borderOpacity(for: .last))

            doubleLinePart()
                .opacity(borderOpacity(for: .middle))
        }
    }

    private func firstItemPart() -> some View {
        VStack(spacing: 0) {
            // - Top half

            ZStack {
                UnevenRoundedRectangle(
                    topLeadingRadius: isFirst && topLeadingRounded
                        ? cornerRadii.topLeading - 1
                        : itemCornerRadii.topLeading,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: isFirst && topTrailingRounded
                        ? cornerRadii.topTrailing - 1
                        : itemCornerRadii.topTrailing
                )
                .strokeBorder(.tint, lineWidth: lineWidth)

                VStack {
                    Color.clear
                    HStack {
                        Spacer()
                            .frame(width: lineWidth)

                        Rectangle()
                            .foregroundStyle(.white)
                            .blendMode(.destinationOut)

                        Spacer()
                            .frame(width: lineWidth)
                    }
                }
            }
            .compositingGroup()

            // - Bottom half

            HStack {
                Rectangle()
                    .frame(width: lineWidth)

                Spacer()

                Rectangle()
                    .frame(width: lineWidth)
            }
            .foregroundStyle(.tint)
        }
    }

    private func lastItemPart() -> some View {
        VStack(spacing: 0) {
            // - Top half

            HStack {
                Rectangle()
                    .frame(width: lineWidth)

                Spacer()

                Rectangle()
                    .frame(width: lineWidth)
            }
            .foregroundStyle(.tint)

            // - Bottom half

            ZStack {
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: isLast && bottomLeadingRounded
                        ? cornerRadii.bottomLeading - 1
                        : itemCornerRadii.bottomLeading,
                    bottomTrailingRadius: isLast && bottomTrailingRounded
                        ? cornerRadii.bottomTrailing - 1
                        : itemCornerRadii.bottomTrailing,
                    topTrailingRadius: 0
                )
                .strokeBorder(.tint, lineWidth: lineWidth)

                VStack {
                    HStack {
                        Spacer()
                            .frame(width: lineWidth)

                        Rectangle()
                            .foregroundStyle(.white)
                            .blendMode(.destinationOut)

                        Spacer()
                            .frame(width: lineWidth)
                    }
                    Color.clear
                }
            }
            .compositingGroup()
        }
    }

    private func doubleLinePart() -> some View {
        HStack {
            Rectangle()
                .frame(width: lineWidth)

            Spacer()

            Rectangle()
                .frame(width: lineWidth)
        }
        .foregroundStyle(.tint)
    }

    private func singleSelectionPart() -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: isFirst && topLeadingRounded
                ? cornerRadii.topLeading - 1 : itemCornerRadii.topLeading,
            bottomLeadingRadius: isLast && bottomLeadingRounded
                ? cornerRadii.bottomLeading - 1 : itemCornerRadii.bottomLeading,
            bottomTrailingRadius: isLast && bottomTrailingRounded
                ? cornerRadii.bottomTrailing - 1 : itemCornerRadii.bottomTrailing,
            topTrailingRadius: isFirst && topTrailingRounded
                ? cornerRadii.topTrailing - 1 : itemCornerRadii.topTrailing
        )
        .strokeBorder(.tint, lineWidth: lineWidth)
    }

    // MARK: Functions

    private func updateDisplayedSelectionPart() {
        if isInSelection {
            displayedSelectionPart = selectionPart
        }
    }

    private var selectionPart: SelectionPart {
        if isFirstInSelection, isLastInSelection {
            .single
        } else if isFirstInSelection {
            .first
        } else if isLastInSelection {
            .last
        } else if isInSelection {
            .middle
        } else {
            .none
        }
    }

    private func borderOpacity(for part: SelectionPart) -> Double {
        renderedSelectionPart == part ? 1 : 0
    }

    private var renderedSelectionPart: SelectionPart {
        isInSelection ? selectionPart : displayedSelectionPart
    }

    private var lineWidth: CGFloat {
        isInSelection ? maxLineWidth : .zero
    }

    private enum SelectionPart {
        case none
        case single
        case first
        case middle
        case last
    }
}

// MARK: - Preview

private struct ListPreview<V>: View where V: Hashable & Comparable {
    @State var items: [V]
    @State var selection: Set<V>
    let add: (inout [V]) -> ()

    var body: some View {
        LuminareSection {
            LuminareButtonRow {
                Button("Add") {
                    add(&items)
                }

                Button("Sort") {
                    withAnimation {
                        items.sort()
                    }
                }
                .disabled(items.isEmpty)

                Button("Remove", role: .destructive) {
                    items.removeAll { selection.contains($0) }
                }
                .disabled(selection.isEmpty)
            }
            .luminareRoundingBehavior(top: true)

            LuminareList(
                items: $items,
                selection: $selection,
                id: \.self
            ) { value in
                Text(verbatim: "\(value.wrappedValue)")
                    .contextMenu {
                        Button("Remove") {
                            if selection.isEmpty {
                                items.removeAll { $0 == value.wrappedValue }
                            } else {
                                items.removeAll { selection.contains($0) }
                            }
                        }
                    }
                    .swipeActions {
                        Button("Swipe me!") {}
                    }
            } emptyView: {
                Text("Empty")
                    .foregroundStyle(.secondary)
            }
            .luminareRoundingBehavior(bottom: true)
        }
    }
}

@available(macOS 15.0, *)
#Preview(
    "LuminareList"
) {
    LuminareForm {
        ListPreview(items: [37, 42, 1, 0], selection: [42]) { items in
            guard items.count < 100 else { return }
            let random = { Int.random(in: 0 ..< 100) }
            var new = random()
            while items.contains(new) {
                new = random()
            }
            items.append(new)
        }
        .luminareListFixedHeight(until: 315)
    }
}

private final class WeakScrollViewReference {
    weak var view: NSScrollView?
}
