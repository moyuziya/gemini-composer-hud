import Foundation

/// SemVer comparable version & safe GitHub Releases update checker (allowlisted URLs, offline-safe, anti-nag).
public struct SemVer: Comparable, Equatable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init?(parsing raw: String) {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^v", with: "", options: .regularExpression)
            .split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        let parts = cleaned.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        self.major = parts[0]
        self.minor = parts[1]
        self.patch = parts.count >= 3 ? parts[2] : 0
    }

    public static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct ReleaseUpdateInfo: Equatable, Sendable {
    public let version: String
    public let releaseURL: URL
    public let summaryNotes: String

    public init(version: String, releaseURL: URL, summaryNotes: String) {
        self.version = version
        self.releaseURL = releaseURL
        self.summaryNotes = summaryNotes
    }
}

public enum ReleaseUpdateResult: Equatable, Sendable {
    case upToDate(current: String)
    case updateAvailable(ReleaseUpdateInfo)
    case offlineOrUnavailable
}

public enum ReleaseUpdateChecker {
    public static let repoOwner = "moyuziya"
    public static let repoName = "gemini-composer-hud"
    public static let latestReleaseAPI = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
    public static let fallbackReleasesPage = URL(string: "https://github.com/\(repoOwner)/\(repoName)/releases")!

    private struct GitHubReleaseDTO: Decodable {
        let tag_name: String?
        let html_url: String?
        let body: String?
    }

    public static func isAllowedReleaseURL(_ url: URL) -> Bool {
        guard url.scheme == "https",
              url.host?.lowercased() == "github.com" else { return false }
        let path = url.path.lowercased()
        return path.hasPrefix("/\(repoOwner)/\(repoName)/releases")
    }

    public static func checkLatest(currentVersion: String) async -> ReleaseUpdateResult {
        var req = URLRequest(url: latestReleaseAPI)
        req.timeoutInterval = 5.0
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("GeminiComposerHUD/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
                return .offlineOrUnavailable
            }
            let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
            guard let tag = dto.tag_name,
                  let latestSem = SemVer(parsing: tag),
                  let currentSem = SemVer(parsing: currentVersion) else {
                return .offlineOrUnavailable
            }
            if latestSem > currentSem {
                let candidateURL = dto.html_url.flatMap(URL.init(string:))
                let safeURL = (candidateURL.map(isAllowedReleaseURL) == true) ? candidateURL! : fallbackReleasesPage
                let cleanBody = String((dto.body ?? "").prefix(220)).trimmingCharacters(in: .whitespacesAndNewlines)
                return .updateAvailable(ReleaseUpdateInfo(
                    version: tag.replacingOccurrences(of: "^v", with: "", options: .regularExpression),
                    releaseURL: safeURL,
                    summaryNotes: cleanBody
                ))
            }
            return .upToDate(current: currentVersion)
        } catch {
            return .offlineOrUnavailable
        }
    }
}
