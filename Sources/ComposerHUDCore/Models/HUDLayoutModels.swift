import CoreGraphics
import Foundation

/// Whether the tracked composer inside `/Applications/Gemini.app` is an Antigravity workspace session
/// (full telemetry + 3 popovers + Git bar + 16-state seasons) or a native Gemini chat view (16-state seasons + ambient halo).
public enum HostComposerMode: String, Equatable, Sendable {
    case antigravityInGemini
    case geminiChat
}

/// Active click-popover kind anchored to the composer.
public enum ActivePopoverKind: String, Equatable, Sendable {
    case context
    case stats
    case quota
    case gitBranch
}

/// How the inline 3 metrics pills fit inside the composer toolbar.
public enum MetricsPlacementMode: Equatable, Sendable {
    /// Full labels (`◔ 25.4%` · `⏱ 153.2 tok/s` · `◎ 95% / 97%`) embedded in the middle empty slot.
    case inlineFull
    /// Tight spacing / abbreviated unit (`153 t/s`) when middle gap is 235...325pt.
    case inlineCompact
    /// Icon + minimal % when middle gap is 160...235pt.
    case inlineMicro
    /// Elevated clean capsule right above the top-right edge of the composer when middle gap < 160pt.
    case elevatedAboveComposer
}

/// Raw geometry read from `Gemini.app` via macOS Accessibility (Quartz top-left origin coordinates).
public struct GeminiComposerGeometry: Equatable, Sendable {
    public let hostMode: HostComposerMode
    public let hostWindowID: Int
    public let hostWindowFrameQuartz: CGRect
    public let composerInnerFrameQuartz: CGRect
    public let modelButtonFrameQuartz: CGRect?
    public let permissionsButtonFrameQuartz: CGRect?
    public let activeConversationId: String?
    public let activeModelName: String?
    public let isHostFrontmost: Bool
    public let isHostVisible: Bool
    public let hasCancelButtonVisible: Bool
    public let isDarkAppearance: Bool

    public init(
        hostMode: HostComposerMode = .antigravityInGemini,
        hostWindowID: Int,
        hostWindowFrameQuartz: CGRect,
        composerInnerFrameQuartz: CGRect,
        modelButtonFrameQuartz: CGRect?,
        permissionsButtonFrameQuartz: CGRect?,
        activeConversationId: String?,
        activeModelName: String? = nil,
        isHostFrontmost: Bool,
        isHostVisible: Bool,
        hasCancelButtonVisible: Bool,
        isDarkAppearance: Bool
    ) {
        self.hostMode = hostMode
        self.hostWindowID = hostWindowID
        self.hostWindowFrameQuartz = hostWindowFrameQuartz
        self.composerInnerFrameQuartz = composerInnerFrameQuartz
        self.modelButtonFrameQuartz = modelButtonFrameQuartz
        self.permissionsButtonFrameQuartz = permissionsButtonFrameQuartz
        self.activeConversationId = activeConversationId
        self.activeModelName = activeModelName
        self.isHostFrontmost = isHostFrontmost
        self.isHostVisible = isHostVisible
        self.hasCancelButtonVisible = hasCancelButtonVisible
        self.isDarkAppearance = isDarkAppearance
    }
}

/// Computed layout inside the fixed-envelope overlay panel (panel-local top-left coordinates).
public struct ComputedOverlayLayout: Equatable, Sendable {
    /// Overlay NSPanel frame in Quartz screen coordinates (top-left origin).
    public let panelFrameQuartz: CGRect
    /// Outer visual composer card rect in panel-local coordinates (top-left origin).
    public let composerCardRect: CGRect
    /// Optional top Git bar rect in panel-local coordinates.
    public let gitBarRect: CGRect?
    /// Inline or elevated 3-indicator bar rect in panel-local coordinates.
    public let metricsBarRect: CGRect
    public let placementMode: MetricsPlacementMode
    /// Fallback interactive hotzones (refined live by actual SwiftUI measured pill bounds).
    public let interactiveRects: [CGRect]

    public init(
        panelFrameQuartz: CGRect,
        composerCardRect: CGRect,
        gitBarRect: CGRect?,
        metricsBarRect: CGRect,
        placementMode: MetricsPlacementMode,
        interactiveRects: [CGRect]
    ) {
        self.panelFrameQuartz = panelFrameQuartz
        self.composerCardRect = composerCardRect
        self.gitBarRect = gitBarRect
        self.metricsBarRect = metricsBarRect
        self.placementMode = placementMode
        self.interactiveRects = interactiveRects
    }
}

/// Pure layout calculator for aligning the transparent overlay cleanly onto `Gemini.app`'s composer.
public enum ComposerLayoutPlanner {
    public static let cardHorizontalInset: CGFloat = 11
    public static let cardTopInset: CGFloat = 8
    public static let cardBottomInset: CGFloat = 8

    public static let envelopeSideMargin: CGFloat = 24
    public static let envelopeTopMarginDefault: CGFloat = 54
    public static let envelopeTopMarginStacked: CGFloat = 84
    public static let envelopeBottomMargin: CGFloat = 18

    public static func plan(
        geometry: GeminiComposerGeometry,
        showGitBar: Bool
    ) -> ComputedOverlayLayout? {
        let inner = geometry.composerInnerFrameQuartz
        guard inner.width >= 260, inner.height >= 48 else { return nil }

        let cardQuartz = CGRect(
            x: inner.minX - cardHorizontalInset,
            y: inner.minY - cardTopInset,
            width: inner.width + cardHorizontalInset * 2,
            height: inner.height + cardTopInset + cardBottomInset
        )

        let isAntigravity = geometry.hostMode == .antigravityInGemini
        let effectiveGit = isAntigravity && showGitBar

        // Pre-classify placement so we know whether Git bar + elevated metrics need vertical stacking.
        let prelimMode = classifyMetricsPlacement(geometry: geometry, cardWidth: cardQuartz.width)
        let needsVerticalStack = effectiveGit && prelimMode == .elevatedAboveComposer && cardQuartz.width < 620
        let topMargin = needsVerticalStack ? envelopeTopMarginStacked : envelopeTopMarginDefault

        let panelQuartz = CGRect(
            x: cardQuartz.minX - envelopeSideMargin,
            y: cardQuartz.minY - topMargin,
            width: cardQuartz.width + envelopeSideMargin * 2,
            height: cardQuartz.height + topMargin + envelopeBottomMargin
        )

        let cardLocal = CGRect(
            x: cardQuartz.minX - panelQuartz.minX,
            y: cardQuartz.minY - panelQuartz.minY,
            width: cardQuartz.width,
            height: cardQuartz.height
        )

        let (metricsLocal, placementMode) = computeMetricsBar(
            geometry: geometry,
            panelQuartz: panelQuartz,
            cardLocal: cardLocal
        )

        var gitBarLocal: CGRect? = nil
        if effectiveGit {
            let gitHeight: CGFloat = 24
            if placementMode == .elevatedAboveComposer {
                if needsVerticalStack {
                    let gitWidth = min(cardLocal.width - 24, 300)
                    gitBarLocal = CGRect(
                        x: cardLocal.minX + 12,
                        y: metricsLocal.minY - gitHeight - 6,
                        width: gitWidth,
                        height: gitHeight
                    )
                } else {
                    let maxGitW = max(120, metricsLocal.minX - (cardLocal.minX + 12) - 10)
                    gitBarLocal = CGRect(
                        x: cardLocal.minX + 12,
                        y: cardLocal.minY - gitHeight - 10,
                        width: min(maxGitW, 280),
                        height: gitHeight
                    )
                }
            } else {
                let gitWidth = min(cardLocal.width - 28, 320)
                gitBarLocal = CGRect(
                    x: cardLocal.minX + 12,
                    y: cardLocal.minY - gitHeight - 10,
                    width: gitWidth,
                    height: gitHeight
                )
            }
        }

        // Pure Gemini Chat mode has zero overlay click hotzones (100% pass-through magical atmosphere!).
        var hotzones: [CGRect] = []
        if isAntigravity {
            hotzones.append(metricsLocal.insetBy(dx: -3, dy: -2))
            if let g = gitBarLocal {
                hotzones.append(g.insetBy(dx: -3, dy: -2))
            }
        }

        return ComputedOverlayLayout(
            panelFrameQuartz: panelQuartz,
            composerCardRect: cardLocal,
            gitBarRect: gitBarLocal,
            metricsBarRect: metricsLocal,
            placementMode: placementMode,
            interactiveRects: hotzones
        )
    }

    private static func classifyMetricsPlacement(geometry: GeminiComposerGeometry, cardWidth: CGFloat) -> MetricsPlacementMode {
        if let leftBtn = geometry.modelButtonFrameQuartz,
           let rightBtn = geometry.permissionsButtonFrameQuartz {
            let gapWidth = (rightBtn.minX - 8) - (leftBtn.maxX + 10)
            if gapWidth >= 312 { return .inlineFull }
            if gapWidth >= 246 { return .inlineCompact }
            // Never squeeze into label-hiding micro mode: elevate cleanly above composer so context % never vanishes!
            return .elevatedAboveComposer
        }
        if cardWidth >= 682 { return .inlineFull }
        if cardWidth >= 616 { return .inlineCompact }
        return .elevatedAboveComposer
    }

    private static func computeMetricsBar(
        geometry: GeminiComposerGeometry,
        panelQuartz: CGRect,
        cardLocal: CGRect
    ) -> (CGRect, MetricsPlacementMode) {
        if let leftBtn = geometry.modelButtonFrameQuartz,
           let rightBtn = geometry.permissionsButtonFrameQuartz {
            let gapMinX = leftBtn.maxX + 10
            let gapMaxX = rightBtn.minX - 8
            let gapWidth = gapMaxX - gapMinX
            let barY = (leftBtn.minY - panelQuartz.minY)
            let barH = max(26, leftBtn.height)

            if gapWidth >= 312 {
                let width = min(gapWidth, 356)
                let x = (gapMinX - panelQuartz.minX) + 2
                return (CGRect(x: x, y: barY, width: width, height: barH), .inlineFull)
            } else if gapWidth >= 246 {
                let x = (gapMinX - panelQuartz.minX) + 1
                return (CGRect(x: x, y: barY, width: gapWidth - 2, height: barH), .inlineCompact)
            }
        } else if cardLocal.width >= 616 {
            let barH: CGFloat = 28
            let barY = cardLocal.maxY - cardBottomInset - barH
            let minBarX = geometry.modelButtonFrameQuartz.map { $0.maxX - panelQuartz.minX + 10 } ?? (cardLocal.minX + 186)
            let barX = max(cardLocal.minX + 186, minBarX)
            let rightReserve: CGFloat = 184
            let width = min(344, (cardLocal.maxX - rightReserve) - barX)
            if width >= 246 {
                return (CGRect(x: barX, y: barY, width: width, height: barH), width >= 312 ? .inlineFull : .inlineCompact)
            }
        }

        let elevatedW = min(cardLocal.width - 20, 328)
        let elevatedH: CGFloat = 26
        return (
            CGRect(
                x: cardLocal.maxX - elevatedW - 10,
                y: cardLocal.minY - elevatedH - 10,
                width: elevatedW,
                height: elevatedH
            ),
            .elevatedAboveComposer
        )
    }

    /// Computes screen-clamped Quartz frame for a click-popover anchored above a trigger rect.
    public static func popoverFrameQuartz(
        triggerQuartz: CGRect,
        popoverSize: CGSize,
        visibleScreenQuartz: CGRect,
        shadowInset: CGFloat = 0
    ) -> CGRect {
        let gap: CGFloat = 8
        let visualW = popoverSize.width - shadowInset * 2
        let visualH = popoverSize.height - shadowInset * 2

        var vx = triggerQuartz.midX - visualW / 2
        var vy = triggerQuartz.minY - visualH - gap

        if vy < visibleScreenQuartz.minY + 10 {
            vy = triggerQuartz.maxY + gap
        }

        vx = max(visibleScreenQuartz.minX + 10, min(vx, visibleScreenQuartz.maxX - visualW - 10))
        vy = max(visibleScreenQuartz.minY + 10, min(vy, visibleScreenQuartz.maxY - visualH - 10))

        return CGRect(
            x: (vx - shadowInset).rounded(),
            y: (vy - shadowInset).rounded(),
            width: popoverSize.width.rounded(),
            height: popoverSize.height.rounded()
        )
    }
}
