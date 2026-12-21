import AppKit
import ComposerHUDCore
import SwiftUI

/// Non-activating borderless transparent NSPanel subclass that never steals focus from `Gemini.app`.
final class FloatingOverlayPanel: NSPanel {
    var allowKeyWindow: Bool = false

    override var canBecomeKey: Bool { allowKeyWindow }
    override var canBecomeMain: Bool { false }
}

/// Manages the transparent composer overlay NSPanel (kernel-level mouse click-through outside interactive pills)
/// and a SINGLE persistent SwiftUI-hosted floating popover NSPanel (never replaces contentView on data updates,
/// preserves `@State` & TextField focus, leaves generous shadow margin, and auto-resizes smoothly on row expansion!).
@MainActor
final class OverlayPanelController {
    static let popoverShadowPadding: CGFloat = 26

    private let overlayPanel: FloatingOverlayPanel
    private let popoverPanel: FloatingOverlayPanel
    private var overlayHosting: NSHostingView<AnyView>?
    private var popoverHosting: NSHostingView<AnyView>?

    private var currentPanelFrameQuartz: CGRect = .zero
    private var currentInteractiveRectsLocal: [CGRect] = []
    private var activeTriggerRectLocal: CGRect = .zero
    private var activePopoverPreferredWidth: CGFloat = 324

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalClickMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var spaceObserver: NSObjectProtocol?

    var onDismissPopover: (() -> Void)?
    var onSpaceDidChange: (() -> Void)?

    init() {
        overlayPanel = FloatingOverlayPanel(
            contentRect: CGRect(x: 0, y: 0, width: 600, height: 140),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        overlayPanel.backgroundColor = .clear
        overlayPanel.isOpaque = false
        overlayPanel.hasShadow = false
        overlayPanel.level = .floating
        overlayPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        overlayPanel.hidesOnDeactivate = false
        overlayPanel.ignoresMouseEvents = true
        overlayPanel.isReleasedWhenClosed = false

        popoverPanel = FloatingOverlayPanel(
            contentRect: CGRect(x: 0, y: 0, width: 376, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        popoverPanel.backgroundColor = .clear
        popoverPanel.isOpaque = false
        popoverPanel.hasShadow = false
        popoverPanel.level = .popUpMenu
        popoverPanel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        popoverPanel.hidesOnDeactivate = false
        popoverPanel.isReleasedWhenClosed = false

        installMonitors()
    }

    func tearDown() {
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m); globalMouseMonitor = nil }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m); localMouseMonitor = nil }
        if let m = globalClickMonitor { NSEvent.removeMonitor(m); globalClickMonitor = nil }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m); globalKeyMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
        if let obs = spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            spaceObserver = nil
        }
        hidePopover()
        overlayPanel.orderOut(nil)
    }

    func setOverlayRootView<V: View>(_ rootView: V) {
        let hosting = NSHostingView(rootView: AnyView(rootView))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        overlayHosting = hosting
        overlayPanel.contentView = hosting
    }

    /// Mounts the persistent popover SwiftUI root ONCE so telemetry refreshes NEVER destroy `@State` or TextField focus!
    func setPopoverRootView<V: View>(_ rootView: V) {
        let hosting = NSHostingView(rootView: AnyView(rootView))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        popoverHosting = hosting
        popoverPanel.contentView = hosting
    }

    func updateInteractiveHotzones(_ rects: [CGRect]) {
        currentInteractiveRectsLocal = rects
        if overlayPanel.isVisible {
            refreshMousePassthrough(mouseAppKit: NSEvent.mouseLocation)
        }
    }

    func updateOverlayGeometry(layout: ComputedOverlayLayout?, hotzones: [CGRect]?, visible: Bool) {
        guard visible, let layout else {
            if overlayPanel.isVisible {
                overlayPanel.orderOut(nil)
            }
            if popoverPanel.isVisible {
                hidePopover()
                onDismissPopover?()
            }
            currentInteractiveRectsLocal = []
            return
        }

        currentPanelFrameQuartz = layout.panelFrameQuartz
        if let hotzones, !hotzones.isEmpty {
            currentInteractiveRectsLocal = hotzones
        } else {
            currentInteractiveRectsLocal = layout.interactiveRects
        }

        let appKitFrame = quartzToAppKit(layout.panelFrameQuartz)
        if overlayPanel.frame.equalTo(appKitFrame) == false {
            overlayPanel.setFrame(appKitFrame, display: true)
        }
        if !overlayPanel.isVisible {
            overlayPanel.orderFront(nil)
        }
        refreshMousePassthrough(mouseAppKit: NSEvent.mouseLocation)
    }

    func presentPopover(triggerRectLocal: CGRect, preferredWidth: CGFloat, allowKey: Bool) {
        activeTriggerRectLocal = triggerRectLocal
        activePopoverPreferredWidth = preferredWidth
        popoverPanel.allowKeyWindow = allowKey

        let pad = Self.popoverShadowPadding
        let measured = popoverHosting?.fittingSize ?? CGSize(width: preferredWidth + pad * 2, height: 320 + pad * 2)
        repositionPopover(contentSizeWithShadow: CGSize(
            width: max(preferredWidth + pad * 2, measured.width),
            height: min(680, max(160 + pad * 2, measured.height))
        ))

        if allowKey {
            popoverPanel.makeKeyAndOrderFront(nil)
        } else {
            popoverPanel.orderFront(nil)
        }
    }

    /// Called live by SwiftUI PreferenceKey whenever expanding categories / more stats changes popover height.
    func updatePopoverContentSize(_ cardSize: CGSize) {
        guard popoverPanel.isVisible, cardSize.width > 40, cardSize.height > 40 else { return }
        let pad = Self.popoverShadowPadding
        let total = CGSize(
            width: max(activePopoverPreferredWidth, cardSize.width) + pad * 2,
            height: min(640, cardSize.height) + pad * 2
        )
        repositionPopover(contentSizeWithShadow: total)
    }

    func hidePopover() {
        if popoverPanel.isVisible {
            popoverPanel.orderOut(nil)
        }
    }

    var isPopoverVisible: Bool {
        popoverPanel.isVisible
    }

    private func repositionPopover(contentSizeWithShadow size: CGSize) {
        let triggerQuartz = CGRect(
            x: currentPanelFrameQuartz.minX + activeTriggerRectLocal.minX,
            y: currentPanelFrameQuartz.minY + activeTriggerRectLocal.minY,
            width: max(20, activeTriggerRectLocal.width),
            height: max(20, activeTriggerRectLocal.height)
        )
        let screenQuartz = visibleScreenQuartz(containing: triggerQuartz.origin)
        let popQuartz = ComposerLayoutPlanner.popoverFrameQuartz(
            triggerQuartz: triggerQuartz,
            popoverSize: size,
            visibleScreenQuartz: screenQuartz,
            shadowInset: Self.popoverShadowPadding
        )
        let popAppKit = quartzToAppKit(popQuartz)
        if !popoverPanel.frame.equalTo(popAppKit) {
            popoverPanel.setFrame(popAppKit, display: true)
        }
    }

    // MARK: - Kernel-Level Click-Through, Global Esc, Outside-Click & Space Switch

    private func installMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            guard let self, self.overlayPanel.isVisible else { return }
            self.refreshMousePassthrough(mouseAppKit: NSEvent.mouseLocation)
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            if let self, self.overlayPanel.isVisible {
                self.refreshMousePassthrough(mouseAppKit: NSEvent.mouseLocation)
            }
            return event
        }
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popoverPanel.isVisible else { return }
            let loc = NSEvent.mouseLocation
            let insideVisualPopover = self.popoverPanel.frame.insetBy(
                dx: Self.popoverShadowPadding * 0.6,
                dy: Self.popoverShadowPadding * 0.6
            ).contains(loc)
            let insideHotzone = self.isPointInOverlayHotzone(mouseAppKit: loc)
            if !insideVisualPopover && !insideHotzone {
                self.onDismissPopover?()
            }
        }
        // Global Esc works even when non-key popovers (.context / .stats / .quota) are open!
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53, let self, self.popoverPanel.isVisible {
                self.onDismissPopover?()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53, let self, self.popoverPanel.isVisible {
                self.onDismissPopover?()
                return nil
            }
            return event
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hidePopover()
                self?.overlayPanel.orderOut(nil)
                self?.onSpaceDidChange?()
            }
        }
    }

    private func refreshMousePassthrough(mouseAppKit: NSPoint) {
        guard overlayPanel.isVisible else { return }
        let hit = isPointInOverlayHotzone(mouseAppKit: mouseAppKit)
        let shouldIgnore = !hit
        if overlayPanel.ignoresMouseEvents != shouldIgnore {
            overlayPanel.ignoresMouseEvents = shouldIgnore
        }
    }

    private func isPointInOverlayHotzone(mouseAppKit: NSPoint) -> Bool {
        guard overlayPanel.frame.contains(mouseAppKit) else { return false }
        let localX = mouseAppKit.x - overlayPanel.frame.minX
        let localY = overlayPanel.frame.height - (mouseAppKit.y - overlayPanel.frame.minY)
        let pt = CGPoint(x: localX, y: localY)
        return currentInteractiveRectsLocal.contains { $0.contains(pt) }
    }

    // MARK: - Quartz (Top-Left Origin) <-> AppKit (Bottom-Left Origin)

    private func primaryScreenHeight() -> CGFloat {
        // NSScreen.screens.first is macOS's primary display (menu bar screen, origin 0,0)
        return NSScreen.screens.first?.frame.height ?? NSScreen.main?.frame.height ?? 1080
    }

    private func quartzToAppKit(_ rect: CGRect) -> CGRect {
        let h = primaryScreenHeight()
        return CGRect(
            x: rect.minX,
            y: h - rect.minY - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    private func visibleScreenQuartz(containing pointQuartz: CGPoint) -> CGRect {
        let primaryH = primaryScreenHeight()
        // Match against full screen.frame first (handles triggers near Dock/Notch on secondary displays!),
        // then return that screen's safe visibleFrame.
        for screen in NSScreen.screens {
            let full = screen.frame
            let fullQuartz = CGRect(
                x: full.minX,
                y: primaryH - full.minY - full.height,
                width: full.width,
                height: full.height
            )
            if fullQuartz.contains(pointQuartz) {
                let vf = screen.visibleFrame
                return CGRect(
                    x: vf.minX,
                    y: primaryH - vf.minY - vf.height,
                    width: vf.width,
                    height: vf.height
                )
            }
        }
        let fallback = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        return CGRect(
            x: fallback.minX,
            y: primaryH - fallback.minY - fallback.height,
            width: fallback.width,
            height: fallback.height
        )
    }
}
