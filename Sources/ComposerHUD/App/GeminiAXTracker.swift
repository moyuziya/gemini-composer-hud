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
        var geminiPopupWindowsAbove: [CGRect] = []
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

            if ownerPid == pid {
                if layer == 0 && rect.width >= 360 && rect.height >= 280 {
                    if geminiWinID == nil {
                        geminiWinID = (info[kCGWindowNumber as String] as? Int) ?? 0
                        geminiBounds = rect
                    }
                    break
                } else if rect.width >= 90 && rect.height >= 60 && alpha > 0.20 {
                    // Native Gemini popup menu / popover window floating ABOVE the main Gemini window
                    geminiPopupWindowsAbove.append(rect)
                }
            } else if ownerPid != myPid {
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

        if let cachedInput = resolvedInput, resolvedParent != nil {
            let role = readString(cachedInput, attr: kAXRoleAttribute)
            let inputRect = readRect(cachedInput)
            let stillValid = !role.isEmpty
                && inputRect != nil
                && inputRect!.width >= 240
                && inputRect!.height >= 22
                && inputRect!.height <= 360
                && winFrame.intersects(inputRect!)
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
                let inpRect = readRect(inp)
                let maxAllowedParentH = max(560, winFrame.height * 0.70)
                if let p = candidateParent,
                   let pr = readRect(p),
                   let ir = inpRect,
                   abs(pr.width - ir.width) <= 60,
                   pr.width >= 240,
                   pr.height >= 42,
                   pr.height <= maxAllowedParentH {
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

        guard let inputRect = readRect(inputEl),
              inputRect.width >= 240, inputRect.height >= 22, inputRect.height <= 360 else {
            cache.messageInput = nil
            cache.composerParent = nil
            return ProbeResult(geometry: nil, isDragging: false, isAccessibilityTrusted: true, diagnosticNote: "输入框区域不可见")
        }

        // Inspect composer toolbar subtree (depth <= 3) for Select model / Permissions / Cancel / open dropdown menus
        var modelBtnRect: CGRect?
        var activeModelName: String?
        var permBtnRect: CGRect?
        var toolbarMaxY: CGFloat?
        var hasCancelBtn = false
        var hasExpandedDropdown = readBool(inputEl, attr: kAXExpandedAttribute)
        scanComposerControls(
            root: parentEl,
            inputRect: inputRect,
            depth: 0,
            modelBtn: &modelBtnRect,
            activeModelName: &activeModelName,
            permBtn: &permBtnRect,
            toolbarMaxY: &toolbarMaxY,
            hasCancel: &hasCancelBtn,
            hasExpandedDropdown: &hasExpandedDropdown
        )

        let webAreaURL = resolvedWebArea.map { readURLString($0) } ?? ""
        let convId = Self.extractConversationId(from: webAreaURL)
        let finalMode: HostComposerMode = (convId != nil || webAreaURL.contains("127.0.0.1") || resolvedMode == .antigravityInGemini || permBtnRect != nil)
            ? .antigravityInGemini
            : .geminiChat

        // Derive composerRect strictly from inputRect + single-row toolbar bounds (NEVER trust an inflated parentRect height
        // when Select model / Add context / Permissions dropdown menus render inside parentEl!)
        let parentRect = readRect(parentEl)
        let expectedToolbarBottom: CGFloat = {
            if finalMode == .antigravityInGemini {
                let rawBottom = max(inputRect.maxY + 30, toolbarMaxY ?? (inputRect.maxY + 30))
                return min(rawBottom, inputRect.maxY + 46)
            } else {
                let pBottom = parentRect?.maxY ?? (inputRect.maxY + 26)
                return min(max(pBottom, inputRect.maxY + 12), inputRect.maxY + 44)
            }
        }()

        // Support optional attachment preview strip right above inputRect without mistaking it for an open dropdown menu
        let hasAttachmentStrip: Bool = {
            guard let pr = parentRect else { return false }
            let aboveDelta = inputRect.minY - pr.minY
            return aboveDelta >= 10 && aboveDelta <= 105 && abs(pr.maxY - expectedToolbarBottom) <= 18
        }()
        let safeTopY = hasAttachmentStrip ? (parentRect?.minY ?? inputRect.minY) : inputRect.minY
        let safeHeight = max(48, expectedToolbarBottom - safeTopY)
        let safeMinX: CGFloat = {
            guard let pr = parentRect, abs(pr.minX - inputRect.minX) <= 16 else { return inputRect.minX }
            return pr.minX
        }()
        let safeWidth: CGFloat = {
            guard let pr = parentRect, abs(pr.width - inputRect.width) <= 24 else { return inputRect.width }
            return pr.width
        }()
        let composerRect = CGRect(x: safeMinX, y: safeTopY, width: safeWidth, height: safeHeight)

        // If a tight composer parentEl suddenly ballooned vertically (e.g. an inline model picker / popover opened inside composer),
        // yield cleanly so the overlay NEVER deforms and NEVER covers Gemini's native dropdown!
        if !CFEqual(parentEl, inputEl),
           let pr = parentRect,
           abs(pr.width - inputRect.width) <= 60,
           (pr.height > safeHeight + 36 || pr.maxY > expectedToolbarBottom + 22) {
            hasExpandedDropdown = true
        }
        if !hasExpandedDropdown && !geminiPopupWindowsAbove.isEmpty {
            let nearComposer = composerRect.insetBy(dx: -40, dy: -320)
            if geminiPopupWindowsAbove.contains(where: { $0.intersects(nearComposer) }) {
                hasExpandedDropdown = true
            }
        }
        if hasExpandedDropdown {
            return ProbeResult(
                geometry: nil,
                isDragging: false,
                isAccessibilityTrusted: true,
                diagnosticNote: "原生菜单展开中（已自动避让）"
            )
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

        let geom = GeminiComposerGeometry(
            hostMode: finalMode,
            hostWindowID: winID,
            hostWindowFrameQuartz: winFrame,
            composerInnerFrameQuartz: composerRect,
            modelButtonFrameQuartz: modelBtnRect,
            permissionsButtonFrameQuartz: permBtnRect,
            activeConversationId: convId,
            activeModelName: activeModelName,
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
        inputRect: CGRect,
        depth: Int,
        modelBtn: inout CGRect?,
        activeModelName: inout String?,
        permBtn: inout CGRect?,
        toolbarMaxY: inout CGFloat?,
        hasCancel: inout Bool,
        hasExpandedDropdown: inout Bool
    ) {
        if depth > 3 { return }
        for cel in readChildren(root) {
            let role = readString(cel, attr: kAXRoleAttribute)
            if role == "AXMenu" || role == "AXPopover" || role == "AXSheet" {
                if let r = readRect(cel), r.height > 44 {
                    hasExpandedDropdown = true
                }
                continue
            }
            if role == "AXList" {
                if let r = readRect(cel) {
                    // Ignore compact attachment/file preview strips positioned cleanly above inputRect
                    let isAttachmentList = (r.maxY <= inputRect.minY + 10 && r.height <= 105)
                    if !isAttachmentList && r.height > 110 {
                        hasExpandedDropdown = true
                    }
                }
                continue
            }
            if role == "AXPopUpButton" || role == "AXButton" || role == "AXMenuButton" {
                if readBool(cel, attr: kAXExpandedAttribute) {
                    hasExpandedDropdown = true
                }
                let desc = readString(cel, attr: kAXDescriptionAttribute)
                let title = readString(cel, attr: kAXTitleAttribute)
                let label = "\(desc) \(title)".lowercased()
                let btnRect = readRect(cel)
                if let r = btnRect,
                   r.height >= 16, r.height <= 42,
                   r.minY >= inputRect.maxY - 8, r.maxY <= inputRect.maxY + 48 {
                    toolbarMaxY = max(toolbarMaxY ?? r.maxY, r.maxY)
                }
                if modelBtn == nil && (label.contains("select model") || label.contains("选择模型")) {
                    if let r = btnRect, r.height <= 44 {
                        modelBtn = r
                    }
                    let combined = !desc.isEmpty ? desc : title
                    if !combined.isEmpty {
                        activeModelName = combined
                    }
                } else if permBtn == nil && (label.contains("permissions") || label.contains("权限") || label.contains("turbo")) {
                    if let r = btnRect, r.height <= 44 {
                        permBtn = r
                    }
                } else if label.contains("cancel") || label.contains("stop generating") || label.contains("停止") {
                    hasCancel = true
                }
            } else if role == "AXGroup" {
                scanComposerControls(
                    root: cel,
                    inputRect: inputRect,
                    depth: depth + 1,
                    modelBtn: &modelBtn,
                    activeModelName: &activeModelName,
                    permBtn: &permBtn,
                    toolbarMaxY: &toolbarMaxY,
                    hasCancel: &hasCancel,
                    hasExpandedDropdown: &hasExpandedDropdown
                )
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

    private func readBool(_ el: AXUIElement, attr: String) -> Bool {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success, let v else { return false }
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        return false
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
