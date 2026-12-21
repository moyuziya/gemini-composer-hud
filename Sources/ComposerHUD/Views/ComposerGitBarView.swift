import ComposerHUDCore
import SwiftUI

/// Compact top workspace & Git branch bar (`本机 · 📁 project · 🌿 branch v`) sitting cleanly above the composer.
struct ComposerGitBarView: View {
    let git: GitWorkspaceSnapshot?
    let isActivePopover: Bool
    let isDark: Bool
    let onOpenFolder: (String) -> Void
    let onTapBranch: (CGRect) -> Void

    @State private var hoverProject = false
    @State private var hoverBranch = false
    @State private var branchFrame: CGRect = .zero

    var body: some View {
        if let git {
            HStack(spacing: 10) {
                // Host environment label (`本机`)
                HStack(spacing: 4) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("本机")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(secondaryColor)

                // Project folder button
                Button {
                    onOpenFolder(git.workspacePath)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.system(size: 10.5, weight: .medium))
                        Text(git.projectName)
                            .font(.system(size: 11.5, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .foregroundStyle(hoverProject ? primaryColor : secondaryColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(hoverProject ? hoverFill : .clear)
                    )
                }
                .buttonStyle(.plain)
                .onHover { hoverProject = $0 }
                .help("在 Finder 中打开 \(git.workspacePath)")

                // Git branch switcher button
                if git.isGitRepo {
                    Button {
                        onTapBranch(branchFrame)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(git.currentBranch)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                            if git.dirtyCount > 0 {
                                Text("•\(git.dirtyCount)")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(SemanticHUDColor.amber)
                            }
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .opacity(0.65)
                        }
                        .foregroundStyle((hoverBranch || isActivePopover) ? primaryColor : secondaryColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill((hoverBranch || isActivePopover) ? hoverFill : .clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .onHover { hoverBranch = $0 }
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { branchFrame = geo.frame(in: .named("overlaySpace")) }
                                .onChange(of: geo.frame(in: .named("overlaySpace"))) { _, next in
                                    branchFrame = next
                                }
                        }
                    )
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(isDark ? Color(hex: 0x1A1F28, alpha: 0.72) : Color.white.opacity(0.76))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06), lineWidth: 0.6)
                    )
            )
        }
    }

    private var primaryColor: Color {
        isDark ? Color.white.opacity(0.92) : Color(hex: 0x1F2937)
    }

    private var secondaryColor: Color {
        isDark ? Color.white.opacity(0.62) : Color(hex: 0x5C6470)
    }

    private var hoverFill: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)
    }
}
