import AppKit
import ComposerHUDCore
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: HUDCoordinator?
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let coord = HUDCoordinator()
        self.coordinator = coord
        self.menuBarController = MenuBarController(coordinator: coord)
        coord.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stop()
    }
}

// Entry point: supports `--render-showcase <dir>`, `--render-icon <out.png>`, `--smoke-telemetry`, or menu-bar daemon mode.
let args = CommandLine.arguments
if let idx = args.firstIndex(of: "--render-icon"), idx + 1 < args.count {
    let outURL = URL(fileURLWithPath: args[idx + 1])
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        do {
            try AppIconRenderer.renderIconPNG(to: outURL)
            print("Rendered app icon PNG to \(outURL.path)")
            exit(0)
        } catch {
            fputs("Icon render failed: \(error)\n", stderr)
            exit(1)
        }
    }
} else if let idx = args.firstIndex(of: "--render-showcase"), idx + 1 < args.count {
    let outDir = URL(fileURLWithPath: args[idx + 1])
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        do {
            try ShowcaseRenderer.renderAll(to: outDir)
            print("Rendered showcase PNGs to \(outDir.path)")
            exit(0)
        } catch {
            fputs("Showcase render failed: \(error)\n", stderr)
            exit(1)
        }
    }
} else if args.contains("--smoke-telemetry") {
    let reader = ConversationTelemetryReader()
    let cid = reader.resolveLatestConversationId() ?? ""
    if let bundle = reader.loadTelemetry(conversationId: cid) {
        print("CID: \(bundle.conversationId)")
        print("Title: \(bundle.title)")
        print("Workspace: \(bundle.workspacePath ?? "none")")
        print("Context: \(bundle.context.usedPercent)% (\(bundle.context.usedTokens)/\(bundle.context.maxTokens)), cacheReuse=\(bundle.context.cacheReusePercent)%, categories=\(bundle.context.categories.count)")
        for c in bundle.context.categories {
            print("  - \(c.label): \(c.tokens) (\(c.percent)%) children=\(c.children.count)")
        }
        print("Stats: model=\(bundle.stats.modelName) turns/steps=\(bundle.stats.turns)/\(bundle.stats.steps) totalTok=\(bundle.stats.totalTokens) avgTps=\(bundle.stats.avgTps) peakTps=\(bundle.stats.peakTps) latestTps=\(bundle.stats.latestTps) cacheHit=\(bundle.stats.cacheHitPercent)% points=\(bundle.stats.recentPoints.count)")
        if let ws = bundle.workspacePath {
            let git = GitWorkspaceReader().inspect(workspacePath: ws)
            print("Git: repo=\(git.isGitRepo) project=\(git.projectName) branch=\(git.currentBranch) dirty=\(git.dirtyCount) branches=\(git.branches.count)")
        }
        exit(0)
    } else {
        fputs("No conversation DB found\n", stderr)
        exit(1)
    }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
