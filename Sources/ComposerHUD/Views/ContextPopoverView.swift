import ComposerHUDCore
import SwiftUI

/// 1:1 recreation of `card-composer.png`'s 【上下文窗口】 click-popover with expandable 10-category breakdown & cache reuse split.
struct ContextPopoverView: View {
    let context: ContextWindowSnapshot
    let isDark: Bool

    @State private var expandedIds: Set<String> = []

    var body: some View {
        PopoverCardChrome(width: 324, isDark: isDark) {
            VStack(alignment: .leading, spacing: 11) {
                // Header
                VStack(alignment: .leading, spacing: 5) {
                    Text("上下文窗口")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(secondaryText)

                    HStack(alignment: .firstTextBaseline) {
                        Text("已使用 \(HUDFormatter.formatPercent(context.usedPercent))")
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(primaryText)
                        Spacer()
                        Text("\(HUDFormatter.compactChineseTokens(context.usedTokens)) / \(HUDFormatter.compactChineseTokens(context.maxTokens))")
                            .font(.system(size: 12.5, weight: .regular))
                            .monospacedDigit()
                            .foregroundStyle(secondaryText)
                    }

                    // Multi-color stacked bar
                    stackedCategoryBar
                        .padding(.top, 2)
                }

                // Expandable category rows
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(context.categories) { item in
                        categoryRow(item)
                    }
                }

                Divider()
                    .overlay(dividerColor)

                // Footer cache reuse vs new input split bar
                VStack(alignment: .leading, spacing: 6) {
                    cacheSplitBar

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: 0x2563EB))
                            .frame(width: 6.5, height: 6.5)
                        Text("缓存复用上下文")
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(primaryText)
                        Spacer()
                        Text(HUDFormatter.compactChineseTokens(context.cachedTokens))
                            .font(.system(size: 12.5, weight: .regular))
                            .monospacedDigit()
                            .foregroundStyle(secondaryText)
                        Text(HUDFormatter.formatPercent(context.cacheReusePercent))
                            .font(.system(size: 12.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(primaryText)
                            .frame(width: 44, alignment: .trailing)
                    }

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(hex: 0xC25E1A))
                            .frame(width: 6.5, height: 6.5)
                        Text("本步新增输入")
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(primaryText)
                        Spacer()
                        Text(HUDFormatter.compactChineseTokens(context.newInputTokens))
                            .font(.system(size: 12.5, weight: .regular))
                            .monospacedDigit()
                            .foregroundStyle(secondaryText)
                        Text(HUDFormatter.formatPercent(context.newInputPercent))
                            .font(.system(size: 12.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(primaryText)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
            .padding(16)
        }
    }

    private var stackedCategoryBar: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let active = context.categories.filter { !$0.isFreeSpace && $0.tokens > 0 }
            let spacing: CGFloat = 1.0
            let totalSpacing = spacing * CGFloat(max(0, active.count - 1))
            let usableW = max(1, w - totalSpacing)
            let cap = CGFloat(max(1, context.maxTokens))
            let rawWidths = active.map { max(1.5, usableW * CGFloat($0.tokens) / cap) }
            let rawSum = rawWidths.reduce(0, +)
            let shrink = rawSum > usableW ? (usableW / rawSum) : 1.0

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.10) : Color(hex: 0xECEFF3))
                HStack(spacing: spacing) {
                    ForEach(Array(active.enumerated()), id: \.element.id) { idx, item in
                        Rectangle()
                            .fill(Color(hex: item.colorHex))
                            .frame(width: rawWidths[idx] * shrink)
                    }
                }
                .clipShape(Capsule(style: .continuous))
            }
        }
        .frame(height: 5.5)
    }

    private var cacheSplitBar: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let reuseRatio = max(0, min(1, context.cacheReusePercent / 100.0))
            let newRatio = max(0, min(1, context.newInputPercent / 100.0))
            HStack(spacing: 1.5) {
                if reuseRatio > 0 {
                    Capsule(style: .continuous)
                        .fill(Color(hex: 0x2563EB))
                        .frame(width: max(3, w * CGFloat(reuseRatio) - 1))
                }
                if newRatio > 0 {
                    Capsule(style: .continuous)
                        .fill(Color(hex: 0xC25E1A))
                        .frame(width: max(3, w * CGFloat(newRatio)))
                }
                if reuseRatio == 0 && newRatio == 0 {
                    Capsule(style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.10) : Color(hex: 0xECEFF3))
                }
            }
        }
        .frame(height: 4.5)
    }

    @ViewBuilder
    private func categoryRow(_ item: ContextCategoryItem) -> some View {
        let hasChildren = !item.children.isEmpty
        let isExpanded = expandedIds.contains(item.id)

        VStack(alignment: .leading, spacing: 4) {
            Button {
                guard hasChildren else { return }
                withAnimation(.easeOut(duration: 0.14)) {
                    if isExpanded { expandedIds.remove(item.id) } else { expandedIds.insert(item.id) }
                }
            } label: {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(item.isFreeSpace ? (isDark ? Color.white.opacity(0.15) : Color(hex: 0xE5E7EB)) : Color(hex: item.colorHex))
                        .frame(width: 8.5, height: 8.5)

                    HStack(spacing: 3) {
                        Text(item.label)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(item.isFreeSpace ? secondaryText : primaryText)
                        if hasChildren {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(mutedText)
                        }
                    }

                    Spacer()

                    Text(HUDFormatter.compactChineseTokens(item.tokens))
                        .font(.system(size: 12.5, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(secondaryText)

                    Text(HUDFormatter.formatPercent(item.percent))
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(item.isFreeSpace ? secondaryText : primaryText)
                        .frame(width: 44, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if hasChildren && isExpanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(item.children.prefix(8)) { child in
                        HStack(spacing: 6) {
                            Text(child.label)
                                .font(.system(size: 11.5, weight: .regular))
                                .foregroundStyle(secondaryText)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Text(HUDFormatter.compactChineseTokens(child.tokens))
                                .font(.system(size: 11.5, weight: .regular))
                                .monospacedDigit()
                                .foregroundStyle(mutedText)
                            Text(HUDFormatter.formatPercent(child.percent))
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(secondaryText)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .padding(.leading, 16)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var primaryText: Color { isDark ? Color.white.opacity(0.92) : Color(hex: 0x1F2430) }
    private var secondaryText: Color { isDark ? Color.white.opacity(0.68) : Color(hex: 0x525B6B) }
    private var mutedText: Color { isDark ? Color.white.opacity(0.55) : Color(hex: 0x6B7280) }
    private var dividerColor: Color { isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07) }
}
