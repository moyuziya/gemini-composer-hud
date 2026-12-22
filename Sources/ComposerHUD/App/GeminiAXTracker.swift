import AppKit
import ApplicationServices
import ComposerHUDCore
import CoreGraphics
import Foundation

/// Documented macOS Accessibility (`AXUIElement`) & `CGWindowList` tracker for `/Applications/Gemini.app` (`com.google.GeminiMacOS`).
/// Runs all AX IPC safely off `@MainActor` with element caching, reverse-order DOM traversal (finds bottom composer fast on long chats),
/// safe `CFGetTypeID` downcasts (zero unchecked `as!`), and messaging timeouts.
final class GeminiAXTracker: @unchecked Sendable {
    static let targetBundleIdentifier = "com.google.GeminiMacOS"

    struct ProbeResult: Sendable {
        let geometry: GeminiComposerGeometry?
        let isDragging: Bool
        let isAccessibilityTrusted: Bool
        let diagnosticNote: String
    }

    private struct CachedHandles {
        var pid: pid_t = 0
        var winID: Int = 0
        var hostMode: HostComposerMode = .antigravityInGemini
        var webArea: AXUIElement?
        var messageInput: AXUIElement?
        var composerParent: AXUIElement?
        var lastFullScanTime: TimeInterval = 0
    }

    private let probeQueue = DispatchQueue(label: "io.github.moyuziya.gemini-composer-hud.ax-probe", qos: .userInteractive)
    private var cache = CachedHandles()
    private var lastWindowOrigin: CGPoint?
    private var lastOriginChangeTime: TimeInterval = 0

    func probeAsync(isDarkAppearance: Bool) async -> ProbeResult {
        await withCheckedContinuation { cont in
            probeQueue.async { [weak self] in
                guard let self else {
                    cont.resume(returning: ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: ""))
                    return
                }
                let result = self.probeSync(isDarkAppearance: isDarkAppearance)
                cont.resume(returning: result)
            }
        }
    }

    private func probeSync(isDarkAppearance: Bool) -> ProbeResult {
        guard AXIsProcessTrusted() else {
            cache = CachedHandles()
            return ProbeResult(
                geometry: nil,
                isDragging: false,
                isAccessibilityTrusted: false,
                diagnosticNote: "需要 macOS 辅助功能权限才能读取 Gemini 输入框位置"
            )
        }

        guard let geminiApp = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == Self.targetBundleIdentifier && !$0.isTerminated
        }) else {
            cache = CachedHandles()
            return ProbeResult(
                geometry: nil,
                isDragging: false,
                isAccessibilityTrusted: true,
                diagnosticNote: "未检测到运行中的 Gemini.app"
            )
        }

        if geminiApp.isHidden {
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "Gemini 已隐藏")
        }

        let pid = geminiApp.processIdentifier
        let isFrontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid

        guard let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "无法读取窗口列表")
        }

        var geminiWinID: Int?
        var geminiBounds: CGRect?
        var occludingRectsAbove: [CGRect] = []
        let myPid = ProcessInfo.processInfo.processIdentifier

        let ignoredSystemBundleIDs: Set<String> = [
            "com.apple.dock",
            "com.apple.WindowManager",
            "com.apple.controlcenter",
            "com.apple.notificationcenterui",
            "com.apple.systemuiserver",
            "com.apple.TextInputMenuAgent"
        ]

        for info in windowList {
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            let ownerPid = (info[kCGWindowOwnerPID as String] as? Int32) ?? 0
            guard let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  rect.width >= 60, rect.height >= 40 else { continue }
            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 1.0
            guard alpha > 0.05 else { continue }

            if ownerPid == pid && layer == 0 && rect.width >= 200 && rect.height >= 200 {
                if geminiWinID == nil {
                    geminiWinID = (info[kCGWindowNumber as String] as? Int) ?? 0
                    geminiBounds = rect
                }
                break
            } else if ownerPid != myPid && ownerPid != pid {
                // Only treat real normal app windows (layer 0), floating user panels (layer 3), or Spotlight
                // as occluders — NEVER macOS Dock's full-screen transparent layer-20 container or menu bar items!
                let isNormalOrFloating = (layer == 0 || layer == 3)
                let ownerName = (info[kCGWindowOwnerName as String] as? String) ?? ""
                let ownerBid = NSRunningApplication(processIdentifier: ownerPid)?.bundleIdentifier ?? ""
                let isSpotlight = (ownerBid == "com.apple.Spotlight" && rect.height > 60)
                if (isNormalOrFloating || isSpotlight)
                    && ownerName != "Window Server"
                    && !ignoredSystemBundleIDs.contains(ownerBid) {
                    occludingRectsAbove.append(rect)
                }
            }
        }

        guard let winID = geminiWinID, let winFrame = geminiBounds else {
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "Gemini 窗口不在当前桌面空间")
        }

        let now = Date().timeIntervalSinceReferenceDate
        if let prev = lastWindowOrigin {
            let delta = hypot(winFrame.origin.x - prev.x, winFrame.origin.y - prev.y)
            if delta > 1.5 {
                lastOriginChangeTime = now
            }
        }
        lastWindowOrigin = winFrame.origin
        let isDragging = (now - lastOriginChangeTime) < 0.16
        if isDragging {
            return ProbeResult(geometry: nil, isDragging: true, isAccessibilityTrusted: true, diagnosticNote: "窗口移动中")
        }

        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.22)

        // Fast O(1) path: validate cached AX handles when window & PID haven't changed.
        if cache.pid != pid || cache.winID != winID {
            cache = CachedHandles(pid: pid, winID: winID)
        }

        var resolvedMode: HostComposerMode = cache.hostMode
        var resolvedWebArea: AXUIElement? = cache.webArea
        var resolvedInput: AXUIElement? = cache.messageInput
        var resolvedParent: AXUIElement? = cache.composerParent

        if let cachedInput = resolvedInput, let cachedParent = resolvedParent {
            let role = readString(cachedInput, attr: kAXRoleAttribute)
            let rect = readRect(cachedParent) ?? readRect(cachedInput)
            let stillValid = !role.isEmpty
                && rect != nil
                && rect!.width >= 260
                && rect!.height >= 36
                && winFrame.intersects(rect!)
            if !stillValid {
                resolvedInput = nil
                resolvedParent = nil
                resolvedWebArea = nil
            }
        }

        // Re-discover only when cache misses (throttled to avoid hammering during view transitions)
        if resolvedInput == nil || resolvedParent == nil {
            if now - cache.lastFullScanTime < 0.25 {
                return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "正在定位输入框...")
            }
            cache.lastFullScanTime = now

            guard let targetWin = locateAXWindow(axApp: axApp, matching: winFrame) else {
                return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "等待 Gemini 窗口就绪")
            }

            let discovery = discoverComposerReverse(in: targetWin, winFrame: winFrame)
            resolvedMode = discovery.mode
            resolvedWebArea = discovery.webArea
            resolvedInput = discovery.messageInput
            if let inp = resolvedInput {
                let candidateParent = readElement(inp, attr: kAXParentAttribute)
                if let p = candidateParent, let pr = readRect(p), pr.width >= 260, pr.height <= 340, pr.height >= 42 {
                    resolvedParent = p
                } else {
                    resolvedParent = inp
                }
            }
            cache.hostMode = resolvedMode
            cache.webArea = resolvedWebArea
            cache.messageInput = resolvedInput
            cache.composerParent = resolvedParent
        }

        guard let inputEl = resolvedInput, let parentEl = resolvedParent else {
            return ProbeResult(
                geometry: nil,
                isDragging: false,
                isAccessibilityTrusted: true,
                diagnosticNote: "等待 Gemini 输入框出现"
            )
        }

        guard let composerRect = readRect(parentEl) ?? readRect(inputEl),
              composerRect.width >= 260, composerRect.height >= 36 else {
            cache.messageInput = nil
            cache.composerParent = nil
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "输入框区域不可见")
        }

        // Occlusion check (12% threshold catches partial overlays, Spotlight, menus, or side windows)
        let composerArea = max(1, composerRect.width * composerRect.height)
        let isOccluded = occludingRectsAbove.contains { above in
            let inter = above.intersection(composerRect)
            guard !inter.isNull else { return false }
            return (inter.width * inter.height) > (composerArea * 0.12)
        }
        if isOccluded {
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "Gemini 输入框被其他窗口遮挡")
        }

        // Inspect composer toolbar subtree (depth <= 3) for Select model / Permissions / Cancel buttons
        var modelBtnRect: CGRect?
        var permBtnRect: CGRect?
        var hasCancelBtn = false
        scanComposerControls(root: parentEl, depth: 0, modelBtn: &modelBtnRect, permBtn: &permBtnRect, hasCancel: &hasCancelBtn)

        let webAreaURL = resolvedWebArea.map { readURLString($0) } ?? ""
        let convId = Self.extractConversationId(from: webAreaURL)
        let finalMode: HostComposerMode = (convId != nil || webAreaURL.contains("127.0.0.1") || resolvedMode == .antigravityInGemini)
            ? .antigravityInGemini
            : .geminiChat

        let geom = GeminiComposerGeometry(
            hostMode: finalMode,
            hostWindowID: winID,
            hostWindowFrameQuartz: winFrame,
            composerInnerFrameQuartz: composerRect,
            modelButtonFrameQuartz: modelBtnRect,
            permissionsButtonFrameQuartz: permBtnRect,
            activeConversationId: convId,
            isHostFrontmost: isFrontmost,
            isHostVisible: true,
            hasCancelButtonVisible: hasCancelBtn,
            isDarkAppearance: isDarkAppearance
        )
        return ProbeResult(
            geometry: geom,
            isDragging: false,
            isAccessibilityTrusted: true,
            diagnosticNote: finalMode == .antigravityInGemini ? "已贴合 Gemini · Antigravity" : "已贴合 Gemini 原生对话"
        )
    }

    // MARK: - Targeted Reverse-Order AX Discovery

    private func locateAXWindow(axApp: AXUIElement, matching winFrame: CGRect) -> AXUIElement? {
        var winsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &winsRef) == .success,
              let arr = winsRef as? [AnyObject] else { return nil }
        let elements = arr.compactMap { Self.asAXElement($0) }
        guard !elements.isEmpty else { return nil }
        for el in elements {
            if let r = readRect(el), abs(r.minX - winFrame.minX) < 12, abs(r.minY - winFrame.minY) < 12 {
                return el
            }
        }
        return elements.first
    }

    private func discoverComposerReverse(in window: AXUIElement, winFrame: CGRect) -> (mode: HostComposerMode, webArea: AXUIElement?, messageInput: AXUIElement?) {
        // Step 1: Locate AXWebArea quickly (shallow depth <= 8) for Antigravity-in-Gemini tabs
        var foundWebArea: AXUIElement?
        var webVisited = 0
        func findWebArea(_ el: AXUIElement, depth: Int) {
            if depth > 8 || webVisited > 120 { return }
            webVisited += 1
            let role = readString(el, attr: kAXRoleAttribute)
            if role == "AXWebArea" {
                let u = readURLString(el)
                if u.contains("/c/") || u.contains("127.0.0.1") || u.contains("localhost") {
                    foundWebArea = el
                    return
                }
                if foundWebArea == nil {
                    foundWebArea = el
                }
            }
            for child in readChildren(el) {
                findWebArea(child, depth: depth + 1)
                if let wa = foundWebArea, readURLString(wa).contains("/c/") { return }
            }
        }
        findWebArea(window, depth: 0)

        let webURL = foundWebArea.map { readURLString($0) } ?? ""
        let isAntigravityWeb = webURL.contains("/c/") || webURL.contains("127.0.0.1") || webURL.contains("localhost")

        // Step 2: Walk children in REVERSE order to find Antigravity composer OR native Gemini chat composer
        let searchRoot = isAntigravityWeb ? (foundWebArea ?? window) : window
        var foundInput: AXUIElement?
        var fallbackNativeInput: AXUIElement?
        var visited = 0
        let lowerHalfY = winFrame.minY + winFrame.height * 0.45

        func findInputReverse(_ el: AXUIElement, depth: Int) {
            if foundInput != nil || depth > 18 || visited > 650 { return }
            visited += 1
            let role = readString(el, attr: kAXRoleAttribute)
            if role == "AXComboBox" || role == "AXTextArea" || role == "AXTextField" {
                let desc = readString(el, attr: kAXDescriptionAttribute)
                let ph = readString(el, attr: kAXPlaceholderValueAttribute)
                let combined = "\(desc) \(ph)".lowercased()
                if desc == "Message input"
                    || combined.contains("message")
                    || combined.contains("ask")
                    || combined.contains("gemini")
                    || combined.contains("输入")
                    || combined.contains("问") {
                    if let r = readRect(el), r.width >= 240, r.height >= 24, r.height <= 320 {
                        foundInput = el
                        return
                    }
                } else if fallbackNativeInput == nil,
                          role == "AXTextArea" || role == "AXComboBox",
                          let r = readRect(el),
                          r.width >= 300, r.height >= 26, r.height <= 300,
                          r.minY >= lowerHalfY {
                    fallbackNativeInput = el
                }
            }
            let children = readChildren(el)
            for child in children.reversed() {
                findInputReverse(child, depth: depth + 1)
                if foundInput != nil { return }
            }
        }
        findInputReverse(searchRoot, depth: 0)

        let chosen = foundInput ?? fallbackNativeInput
        let mode: HostComposerMode = isAntigravityWeb ? .antigravityInGemini : .geminiChat
        return (mode, foundWebArea, chosen)
    }

    private func scanComposerControls(
        root: AXUIElement,
        depth: Int,
        modelBtn: inout CGRect?,
        permBtn: inout CGRect?,
        hasCancel: inout Bool
    ) {
        if depth > 3 { return }
        for cel in readChildren(root) {
            let role = readString(cel, attr: kAXRoleAttribute)
            if role == "AXPopUpButton" || role == "AXButton" || role == "AXMenuButton" {
                let desc = readString(cel, attr: kAXDescriptionAttribute)
                let title = readString(cel, attr: kAXTitleAttribute)
                let label = "\(desc) \(title)".lowercased()
                if modelBtn == nil && (label.contains("select model") || label.contains("选择模型")) {
                    modelBtn = readRect(cel)
                } else if permBtn == nil && (label.contains("permissions") || label.contains("权限") || label.contains("turbo")) {
                    permBtn = readRect(cel)
                } else if label.contains("cancel") || label.contains("stop generating") || label.contains("停止") {
                    hasCancel = true
                }
            } else if role == "AXGroup" {
                scanComposerControls(root: cel, depth: depth + 1, modelBtn: &modelBtn, permBtn: &permBtn, hasCancel: &hasCancel)
            }
        }
    }

    static func extractConversationId(from rawURL: String) -> String? {
        guard let range = rawURL.range(of: "/c/") else { return nil }
        let tail = rawURL[range.upperBound...]
        let id = tail.split(whereSeparator: { $0 == "/" || $0 == "?" || $0 == "#" }).first.map(String.init) ?? ""
        return ConversationTelemetryReader.isValidConversationId(id) ? id : nil
    }

    // MARK: - Safe CF/AX Attribute Helpers (Zero Unchecked `as!`)

    private static func asAXElement(_ ref: AnyObject?) -> AXUIElement? {
        guard let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(ref, to: AXUIElement.self)
    }

    private static func asAXValue(_ ref: AnyObject?) -> AXValue? {
        guard let ref, CFGetTypeID(ref) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(ref, to: AXValue.self)
    }

    private func readChildren(_ el: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &ref) == .success,
              let arr = ref as? [AnyObject] else { return [] }
        return arr.compactMap { Self.asAXElement($0) }
    }

    private func readString(_ el: AXUIElement, attr: String) -> String {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return "" }
        return (v as? String) ?? ""
    }

    private func readURLString(_ el: AXUIElement) -> String {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, "AXURL" as CFString, &v) == .success else { return "" }
        if let url = v as? URL { return url.absoluteString }
        if let str = v as? String { return str }
        return ""
    }

    private func readElement(_ el: AXUIElement, attr: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success else { return nil }
        return Self.asAXElement(v)
    }

    private func readRect(_ el: AXUIElement) -> CGRect? {
        var posV: CFTypeRef?
        var szV: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &posV) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &szV) == .success,
              let posVal = Self.asAXValue(posV),
              let szVal = Self.asAXValue(szV) else {
            return nil
        }
        var pt = CGPoint.zero
        var sz = CGSize.zero
        guard AXValueGetValue(posVal, .cgPoint, &pt),
              AXValueGetValue(szVal, .cgSize, &sz) else {
            return nil
        }
        return CGRect(origin: pt, size: sz)
    }
}
