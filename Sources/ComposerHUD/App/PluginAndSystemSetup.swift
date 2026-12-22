import AppKit
import ApplicationServices
import Foundation
import ServiceManagement

/// Zero-friction setup helpers for Accessibility permission, bundled official sidecar plugin install,
/// and native macOS Launch-at-Login (`SMAppService.mainApp`).
@MainActor
enum SystemSetupHelpers {
    static let pluginInstallDir: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".gemini/config/plugins/gemini-composer-hud")

    static var isPluginInstalled: Bool {
        FileManager.default.fileExists(
            atPath: pluginInstallDir.appendingPathComponent("sidecars/composer_hud/main.mjs").path
        ) && FileManager.default.fileExists(
            atPath: pluginInstallDir.appendingPathComponent("hooks/sync_quota.py").path
        )
    }

    static var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    static func requestAccessibilityAndOpenSettings() {
        let promptKey = "AXTrustedCheckOptionPrompt"
        let opts = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Finds an executable Node.js binary across Apple Silicon Homebrew, Intel `/usr/local`, nvm, volta, and fnm.
    static func discoverNodeBinary() -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates: [String] = [
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "\(home)/.volta/bin/node",
            "\(home)/.asdf/shims/node",
            "/usr/bin/node"
        ]
        // Also scan nvm versions (newest first)
        let nvmDir = "\(home)/.nvm/versions/node"
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvmDir) {
            for v in versions.sorted(by: >) {
                candidates.append("\(nvmDir)/\(v)/bin/node")
            }
        }
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return "/usr/local/bin/node"
    }

    /// Installs the official Antigravity quota bridge sidecar bundled inside `Contents/Resources/plugin`
    /// into `~/.gemini/config/plugins/gemini-composer-hud` and patches `sidecar.json` with the host's absolute `node` path.
    static func installBundledQuotaPlugin() -> Result<String, Error> {
        guard let bundledPlugin = Bundle.main.resourceURL?.appendingPathComponent("plugin"),
              FileManager.default.fileExists(atPath: bundledPlugin.appendingPathComponent("plugin.json").path) else {
            return .failure(NSError(
                domain: "SystemSetupHelpers",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "未在应用包内找到内置插件目录，请通过项目脚本 install-plugin.sh 安装"]
            ))
        }

        let fm = FileManager.default
        do {
            try fm.createDirectory(at: pluginInstallDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: pluginInstallDir.path) {
                try fm.removeItem(at: pluginInstallDir)
            }
            try fm.copyItem(at: bundledPlugin, to: pluginInstallDir)

            let hookScript = pluginInstallDir.appendingPathComponent("hooks/sync_quota.py")
            if fm.fileExists(atPath: hookScript.path) {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookScript.path)
            }

            let sidecarJSON = pluginInstallDir.appendingPathComponent("sidecars/composer_hud/sidecar.json")
            let nodePath = discoverNodeBinary()
            if let data = try? Data(contentsOf: sidecarJSON),
               var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                dict["command"] = nodePath
                let updated = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
                try updated.write(to: sidecarJSON, options: .atomic)
            }
            return .success(nodePath)
        } catch {
            return .failure(error)
        }
    }
}
