import Foundation
import os

/// Deadlock-free, timeout-bounded local Git repository inspector and safe branch switcher.
public final class GitWorkspaceReader: Sendable {
    public init() {}

    public func inspect(workspacePath: String) -> GitWorkspaceSnapshot {
        let url = URL(fileURLWithPath: workspacePath)
        let projectName = url.lastPathComponent.isEmpty ? workspacePath : url.lastPathComponent

        guard FileManager.default.fileExists(atPath: workspacePath) else {
            return GitWorkspaceSnapshot(
                workspacePath: workspacePath,
                projectName: projectName,
                isGitRepo: false,
                currentBranch: "",
                dirtyCount: 0
            )
        }

        guard let topRes = runGit(["rev-parse", "--show-toplevel"], at: workspacePath, timeoutSec: 2.0),
              topRes.status == 0,
              !topRes.stdout.isEmpty else {
            return GitWorkspaceSnapshot(
                workspacePath: workspacePath,
                projectName: projectName,
                isGitRepo: false,
                currentBranch: "",
                dirtyCount: 0
            )
        }
        let topLevel = topRes.stdout

        let currentBranch = runGit(["rev-parse", "--abbrev-ref", "HEAD"], at: topLevel, timeoutSec: 2.0)?.stdout ?? "HEAD"
        let porcelain = runGit(["status", "--porcelain"], at: topLevel, timeoutSec: 2.5)?.stdout ?? ""
        let dirtyCount = porcelain.split(whereSeparator: \.isNewline).count

        var ahead = 0
        var behind = 0
        if let countsRes = runGit(["rev-list", "--left-right", "--count", "@{u}...HEAD"], at: topLevel, timeoutSec: 2.0),
           countsRes.status == 0 {
            let parts = countsRes.stdout.split(whereSeparator: \.isWhitespace)
            if parts.count == 2 {
                behind = Int(parts[0]) ?? 0
                ahead = Int(parts[1]) ?? 0
            }
        }

        let worktreeOut = runGit(["worktree", "list", "--porcelain"], at: topLevel, timeoutSec: 2.0)?.stdout ?? ""
        let worktreeByBranch = parseWorktrees(worktreeOut, currentTop: topLevel)

        let rawBranches = runGit(["for-each-ref", "--sort=-committerdate", "--format=%(refname:short)", "refs/heads"], at: topLevel, timeoutSec: 2.0)?.stdout ?? ""
        let branches: [GitBranchItem] = rawBranches
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.isEmpty }
            .map { name in
                GitBranchItem(
                    name: name,
                    isCurrent: name == currentBranch,
                    worktreePath: worktreeByBranch[name]
                )
            }

        return GitWorkspaceSnapshot(
            workspacePath: topLevel,
            projectName: URL(fileURLWithPath: topLevel).lastPathComponent,
            isGitRepo: true,
            currentBranch: currentBranch,
            dirtyCount: dirtyCount,
            aheadCount: ahead,
            behindCount: behind,
            branches: branches
        )
    }

    public func switchBranch(to branchName: String, at workspacePath: String) -> Result<String, Error> {
        let trimmed = branchName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("-"), !trimmed.contains("..") else {
            return .failure(NSError(domain: "GitWorkspaceReader", code: 1, userInfo: [NSLocalizedDescriptionKey: "无效分支名"]))
        }

        // Verify local branch ref exists explicitly so there is zero ref/path ambiguity.
        guard let verify = runGit(["show-ref", "--verify", "--quiet", "refs/heads/\(trimmed)"], at: workspacePath, timeoutSec: 2.0),
              verify.status == 0 else {
            return .failure(NSError(domain: "GitWorkspaceReader", code: 2, userInfo: [NSLocalizedDescriptionKey: "本地分支 \(trimmed) 不存在"]))
        }

        guard let result = runGit(["switch", "--", trimmed], at: workspacePath, timeoutSec: 4.0) else {
            return .failure(NSError(domain: "GitWorkspaceReader", code: 3, userInfo: [NSLocalizedDescriptionKey: "切换分支超时或命令无法启动"]))
        }

        if result.status == 0 {
            return .success("已切换到分支 \(trimmed)")
        }
        let msg = result.stderr.isEmpty ? "切换失败（请先处理未提交变更）" : result.stderr
        return .failure(NSError(domain: "GitWorkspaceReader", code: Int(result.status), userInfo: [NSLocalizedDescriptionKey: msg]))
    }

    private func parseWorktrees(_ porcelain: String, currentTop: String) -> [String: String] {
        var map: [String: String] = [:]
        var currentPath: String?
        for line in porcelain.split(whereSeparator: \.isNewline) {
            let s = String(line)
            if s.hasPrefix("worktree ") {
                currentPath = String(s.dropFirst("worktree ".count))
            } else if s.hasPrefix("branch refs/heads/"), let path = currentPath {
                let branch = String(s.dropFirst("branch refs/heads/".count))
                if path != currentTop {
                    map[branch] = URL(fileURLWithPath: path).lastPathComponent
                }
            }
        }
        return map
    }

    private struct GitCommandResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    /// Runs `/usr/bin/git` with concurrent stdout/stderr draining (zero 64KB pipe deadlock) and a hard timeout watchdog.
    private func runGit(_ args: [String], at directory: String, timeoutSec: TimeInterval) -> GitCommandResult? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", directory] + args

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let outGroup = DispatchGroup()
        let outLock = OSAllocatedUnfairLock(initialState: Data())
        let errLock = OSAllocatedUnfairLock(initialState: Data())
        let exitSem = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exitSem.signal() }

        do {
            try process.run()
        } catch {
            return nil
        }

        // Drain both pipes concurrently BEFORE waiting for exit so large output can never deadlock!
        outGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            outLock.withLock { $0 = data }
            outGroup.leave()
        }
        outGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            errLock.withLock { $0 = data }
            outGroup.leave()
        }

        if exitSem.wait(timeout: .now() + timeoutSec) == .timedOut {
            process.terminate()
            _ = exitSem.wait(timeout: .now() + 0.5)
            return nil
        }

        _ = outGroup.wait(timeout: .now() + 0.8)
        let outData = outLock.withLock { $0 }
        let errData = errLock.withLock { $0 }
        let stdout = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let stderr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return GitCommandResult(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }
}
