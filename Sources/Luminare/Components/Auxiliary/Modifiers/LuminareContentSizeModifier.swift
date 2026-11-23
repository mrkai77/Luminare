//
//  LuminareContentSizeModifier.swift
//  Luminare
//
//  Created by KrLite on 2025/4/12.
//

import SwiftUI

public struct LuminareContentSizeModifier: ViewModifier {
    @Environment(\.luminareMinHeight) private var minHeight
    private let aspectRatio: CGFloat?
    private let contentMode: ContentMode?
    private let hasFixedHeight: Bool
    private let isCompressible: Bool

    public init(
        aspectRatio: CGFloat? = nil,
        contentMode: ContentMode? = nil,
        hasFixedHeight: Bool = false,
        isCompressible: Bool = false
    ) {
        self.aspectRatio = aspectRatio
        self.contentMode = contentMode
        self.hasFixedHeight = hasFixedHeight
        self.isCompressible = isCompressible
    }

    public func body(content: Content) -> some View {
        if let contentMode {
            Group {
                if isConstrained {
                    content
                        .frame(
                            minWidth: minWidth, maxWidth: .infinity,
                            minHeight: minHeight,
                            maxHeight: hasFixedHeight ? nil : .infinity
                        )
                        .aspectRatio(
                            aspectRatio,
                            contentMode: contentMode
                        )
                } else {
                    content
                        .frame(
                            maxWidth: .infinity, minHeight: minHeight,
                            maxHeight: .infinity
                        )
                }
            }
            .fixedSize(
                horizontal: contentMode == .fit && !isCompressible,
                vertical: hasFixedHeight
            )
            .modifier(CompressingToFitWidth(isEnabled: contentMode == .fit && isCompressible))
        } else {
            content
                .fixedSize(
                    horizontal: false,
                    vertical: hasFixedHeight
                )
        }
    }

    private var isConstrained: Bool {
        guard let contentMode else { return false }
        return contentMode == .fit || hasFixedHeight
    }

    private var minWidth: CGFloat? {
        if hasFixedHeight, let aspectRatio {
            minHeight * aspectRatio
        } else {
            nil
        }
    }
}

/// Keeps a view at most as wide as its content, while letting it shrink below that when there isn't room
private struct CompressingToFitWidth: ViewModifier {
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            FittingWidthLayout {
                content
            }
        } else {
            content
        }
    }
}

private struct FittingWidthLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let subview = subviews.first else {
            return .zero
        }

        let contentWidth = subview.sizeThatFits(.unspecified).width
        let width = min(proposal.width ?? contentWidth, contentWidth)
        return subview.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
