import ComposerHUDCore
import SwiftUI

/// Interactive Git branch switcher popover opened from the composer top Git bar.
struct GitBranchPopoverView: View {
    let git: GitWorkspaceSnapshot
    let isDark: Bool
    let statusMessage: String?
    let onSelectBranch: (String) -> Void
    let onOpenInFinder: () -> Void

    @State private var query = ""

    private var filteredBranches: [GitBranchItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return git.branches }
        return git.branches.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        PopoverCardChrome(width: 274, isDark: isDark) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(git.projectName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Text(git.dirtyCount > 0 ? "工作区有 \(git.dirtyCount) 处未提交变更" : "工作区干净")
                            .font(.system(size: 11))
                            .foregroundStyle(git.dirtyCount > 0 ? SemanticHUDColor.amber : secondaryText)
                    }
                    Spacer()
                    Button(action: onOpenInFinder) {
                        Image(systemName: "folder")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(secondaryText)
                            .padding(5)
                    }
                    .buttonStyle(.plain)
                    .help("在 Finder 中打开目录")
                }

                // Search bar
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(mutedText)
                    TextField("搜索本地分支...", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(primaryText)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.06) : Color(hex: 0xF3F4F6))
                )

                if let msg = statusMessage, !msg.isEmpty {
                    Text(msg)
                        .font(.system(size: 11))
                        .foregroundStyle(msg.contains("已切换") ? SemanticHUDColor.green(isDark: isDark) : SemanticHUDColor.red(isDark: isDark))
                        .fixedSize(horizontal: false, vertical: true)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(filteredBranches) { branch in
                            Button {
                                guard !branch.isCurrent, branch.worktreePath == nil else { return }
                                onSelectBranch(branch.name)
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: branch.isCurrent ? "checkmark" : "arrow.triangle.branch")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(branch.isCurrent ? SemanticHUDColor.green(isDark: isDark) : mutedText)
                                        .frame(width: 14)

                                    Text(branch.name)
                                        .font(.system(size: 12.5, weight: branch.isCurrent ? .semibold : .regular))
                                        .foregroundStyle(branch.worktreePath != nil ? mutedText : primaryText)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Spacer()

                                    if let wt = branch.worktreePath {
                                        Text("worktree: \(wt)")
                                            .font(.system(size: 10))
                                            .foregroundStyle(mutedText)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                            )
                                    }
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(branch.isCurrent ? (isDark ? Color.white.opacity(0.07) : Color(hex: 0xF3F4F6)) : .clear)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 200)
            }
            .padding(14)
        }
    }

    private var primaryText: Color { isDark ? Color.white.opacity(0.92) : Color(hex: 0x1F2430) }
    private var secondaryText: Color { isDark ? Color.white.opacity(0.68) : Color(hex: 0x525B6B) }
    private var mutedText: Color { isDark ? Color.white.opacity(0.56) : Color(hex: 0x64748B) }
}
