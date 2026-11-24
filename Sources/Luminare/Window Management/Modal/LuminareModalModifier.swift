//
//  LuminareModalModifier.swift
//  Luminare
//
//  Created by Kai Azim on 2024-04-16.
//

import SwiftUI

struct LuminareModalModifier<ModalContent>: ViewModifier
    where ModalContent: View {
    @Environment(\.luminareTintColor) private var tintColor
    @Environment(\.luminareModalStyle) private var style
    @Environment(\.luminareModalCornerRadius) private var modalCornerRadius
    @Environment(\.luminareModalPresentation) private var modalPresentation
    @Environment(\.luminareModalClosesOnDefocus) private var modalClosesOnDefocus

    @State private var panelController: NSWindowController?

    @Binding var isPresented: Bool
    @ViewBuilder var content: () -> ModalContent

    func body(content: Content) -> some View {
        switch style {
        case .sheet:
            content
                .onChange(of: isPresented) { newValue in
                    if newValue {
                        presentSheet()
                    } else {
                        closeSheet()
                    }
                }
                // A view can appear already presenting, which `onChange` never sees
                .onAppear {
                    if isPresented {
                        presentSheet()
                    }
                }
                .onDisappear {
                    isPresented = false
                    closeSheet()
                }
        case let .popover(attachmentAnchor, arrowEdge):
            content
                .popover(
                    isPresented: $isPresented,
                    attachmentAnchor: attachmentAnchor,
                    arrowEdge: arrowEdge
                ) {
                    self.content()
                        .luminareTint(overridingWith: tintColor)
                }
        }
    }

    private func presentSheet() {
        guard panelController?.window == nil else { return }
        let modalContent = {
            LuminareModalView {
                content()
                    .luminareTint(overridingWith: tintColor)
            }
        }
        let initialOrigin: (CGRect) -> CGPoint = { modalPresentation.origin(of: $0) }
        let onClose = { isPresented = false }

        // Only override the corner radius when one is specified,
        // so that macOS can otherwise adjust it, such as to match a display's rounded corners
        let panel: LuminareWindow = if let modalCornerRadius {
            LuminareCustomCornerRadiusWindow(
                _internalConfiguration: (),
                cornerRadius: modalCornerRadius,
                titleBarButtonConfiguration: nil,
                canBecomeMain: false,
                closesOnDefocus: modalClosesOnDefocus,
                initialOrigin: initialOrigin,
                onClose: onClose,
                content: modalContent
            )
        } else {
            LuminareWindow(
                _internalConfiguration: (),
                titleBarButtonConfiguration: nil,
                canBecomeMain: false,
                closesOnDefocus: modalClosesOnDefocus,
                initialOrigin: initialOrigin,
                onClose: onClose,
                content: modalContent
            )
        }
        panel.level = .floating
        panel.collectionBehavior.formUnion(.fullScreenAuxiliary)
        panel.animationBehavior = .documentWindow

        DispatchQueue.main.async {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(panel.contentView)
        }

        panelController = .init(window: panel)
    }

    private func closeSheet() {
        panelController?.close()
        panelController = nil
    }
}
