import SwiftUI

/// Lays words out left to right, wrapping into rows, each row aligned per `alignment`.
struct FlowLayout: Layout {
    var alignment: LyricAlignment = .leading
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4
    /// Gathers the words into a block instead of filling each row.
    var compact = false
    /// Words that belong with the one after them, kept on its row where possible (compact only).
    var leads: Set<Int> = []

    struct Cache {
        var sizes: [CGSize] = []
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(sizes: subviews.map { $0.sizeThatFits(.unspecified) })
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let rows = rows(maxWidth: proposal.width ?? .infinity, sizes: cache.sizes)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: max(0, proposal.width.map { min($0, width) } ?? width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        var y = bounds.minY
        for row in rows(maxWidth: bounds.width, sizes: cache.sizes) {
            let slack = bounds.width - row.width
            var x = bounds.minX + {
                switch alignment {
                case .leading: return 0
                case .center: return slack / 2
                case .trailing: return slack
                }
            }()
            for index in row.indices {
                let size = CGSize(width: min(cache.sizes[index].width, bounds.width), height: cache.sizes[index].height)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(maxWidth available: CGFloat, sizes: [CGSize]) -> [Row] {
        // A word wider than the room gets the room; its text shrinks to fit.
        let sizes = sizes.map { CGSize(width: min($0.width, available), height: $0.height) }
        let area = sizes.reduce(0) { $0 + ($1.width + spacing) * ($1.height + lineSpacing) }
        let widest = sizes.map(\.width).max() ?? 0
        let maxWidth = compact && available.isFinite ? min(available, max(widest, (area * 3.4).squareRoot())) : available
        if compact, available.isFinite {
            return Self.balancedBreaks(sizes.map(\.width), spacing: spacing, target: maxWidth, limit: available, leads: leads).map { range in
                let row = sizes[range]
                return Row(indices: Array(range), width: row.reduce(0) { $0 + $1.width } + spacing * CGFloat(row.count - 1),
                           height: row.map(\.height).max() ?? 0)
            }
        }
        var rows: [Row] = []
        var current = Row()
        for (index, size) in sizes.enumerated() {
            let added = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if added > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

extension FlowLayout {
    /// Breaks words into rows of about the same width, none wider than `limit`.
    static func balancedBreaks(_ widths: [CGFloat], spacing: CGFloat, target: CGFloat, limit: CGFloat, leads: Set<Int>) -> [Range<Int>] {
        guard !widths.isEmpty else { return [] }
        // best[i]: the least uneven way to lay out the words from i on, and where its first row ends.
        var best = [(cost: Double, end: Int)](repeating: (.infinity, widths.count), count: widths.count + 1)
        best[widths.count] = (0, widths.count)
        for start in stride(from: widths.count - 1, through: 0, by: -1) {
            var width: CGFloat = 0
            for end in (start + 1)...widths.count {
                width += widths[end - 1] + (end - 1 > start ? spacing : 0)
                if width > limit + 0.5, end - start > 1 { break }
                let short = Double((target - width) / max(1, target))
                var cost = short * short
                if end < widths.count, leads.contains(end - 1) { cost += 0.5 }
                if end - start == 1, widths.count > 3, width < target * 0.4 { cost += 0.3 }
                cost += best[end].cost
                if cost < best[start].cost { best[start] = (cost, end) }
            }
        }
        var rows: [Range<Int>] = [], start = 0
        while start < widths.count {
            let end = max(start + 1, best[start].end)
            rows.append(start..<end)
            start = end
        }
        return rows
    }
}

extension LyricRenderContext {
    var wordSpacing: CGFloat { fontSize * 0.28 }
    var rowSpacing: CGFloat { fontSize * 0.22 }

    /// Words to lay out; a line without words (e.g. "♪") becomes one pseudo-word.
    var layoutWords: [TimedWord] {
        line.words.isEmpty
            ? [TimedWord(text: line.displayText, start: line.start, end: line.end)]
            : line.words
    }

    func fillForLayoutWord(_ index: Int) -> Double {
        line.words.isEmpty ? progress : fill(ofWord: index)
    }
}
