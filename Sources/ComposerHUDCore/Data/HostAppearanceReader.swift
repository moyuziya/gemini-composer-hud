import Foundation
import os

/// Strictly read-only, mtime-cached reader for Antigravity-in-Gemini's configured UI theme
/// (`~/.gemini/config/config.json` -> `userSettings.themeMode`), so the HUD matches `Gemini.app`'s
/// actual Light/Dark canvas even when macOS system appearance differs (e.g. macOS Dark + Gemini Light).
/// Reads ONLY the `userSettings.themeMode` enum string; ignores and discards all other fields.
public final class HostAppearanceReader: Sendable {
    public let configFileURL: URL

    private struct CacheState: Sendable {
        var lastMtime: TimeInterval = -1
        var lastSize: Int64 = -1
        var cachedIsDark: Bool? = nil
    }

    private let lock = OSAllocatedUnfairLock(initialState: CacheState())

    public init(
        configFileURL: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/config.json")
    ) {
        self.configFileURL = configFileURL
    }

    /// Returns `true` for explicit dark mode, `false` for explicit light mode, or `nil` to follow macOS system appearance.
    public func readAntigravityThemeIsDark() -> Bool? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: configFileURL.path),
              let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970,
              let size = (attrs[.size] as? NSNumber)?.int64Value,
              size > 0, size <= 2_097_152 else {
            return nil
        }

        let cached: (hit: Bool, value: Bool?) = lock.withLock { state in
            if state.lastMtime == mtime && state.lastSize == size {
                return (true, state.cachedIsDark)
            }
            return (false, nil)
        }
        if cached.hit {
            return cached.value
        }

        let parsed = Self.parseThemeIsDark(fromFileAt: configFileURL)
        lock.withLock { state in
            state.lastMtime = mtime
            state.lastSize = size
            state.cachedIsDark = parsed
        }
        return parsed
    }

    private struct MinimalConfig: Decodable {
        struct UserSettings: Decodable {
            let themeMode: String?
        }
        let userSettings: UserSettings?
    }

    public static func parseThemeIsDark(from data: Data) -> Bool? {
        guard let decoded = try? JSONDecoder().decode(MinimalConfig.self, from: data),
              let raw = decoded.userSettings?.themeMode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              !raw.isEmpty else {
            return nil
        }
        if raw.contains("LIGHT") { return false }
        if raw.contains("DARK") { return true }
        return nil
    }

    private static func parseThemeIsDark(fromFileAt url: URL) -> Bool? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return parseThemeIsDark(from: data)
    }
}
