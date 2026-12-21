//
//  MindMapLayout.swift
//  EzPlanner
//
//  Computes node positions for each mind map layout style.
//

import SwiftUI

enum PlannerMetrics {
    /// Default corner radius for every node (mind map nodes and Gantt bars).
    static let cornerRadius: CGFloat = 14
}

enum PlannerPalette {
    static let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .red]

    static func color(_ index: Int) -> Color {
        colors[((index % colors.count) + colors.count) % colors.count]
    }
}

struct MindMapLayout {
    static let nodeSize = CGSize(width: 170, height: 46)
    static let padding: CGFloat = 40

    private static let horizontalGap: CGFloat = 80
    private static let verticalGap: CGFloat = 18
    private static let siblingGap: CGFloat = 24
    private static let levelGap: CGFloat = 70
    private static let ringGap: CGFloat = 250

    enum Curve { case horizontal, vertical, straight }

    struct Placed: Identifiable {
        let node: MindNode
        let depth: Int
        let center: CGPoint
        var id: UUID { node.id }
    }

    struct Edge: Identifiable {
        let parentID: UUID
        let childID: UUID
        let from: CGPoint
        let to: CGPoint
        let depth: Int
        let curve: Curve
        var id: UUID { childID }
    }

    private(set) var placed: [Placed] = []
    private(set) var edges: [Edge] = []
    private(set) var size: CGSize = .zero

    init(root: MindNode, style: MindMapLayoutStyle) {
        let w = Self.nodeSize.width
        let h = Self.nodeSize.height
        var centers: [UUID: CGPoint] = [:]

        func visible(_ node: MindNode) -> [MindNode] { node.isCollapsed ? [] : node.children }

        func leafCount(_ node: MindNode) -> Int {
            let kids = visible(node)
            return kids.isEmpty ? 1 : kids.reduce(0) { $0 + leafCount($1) }
        }

        // Left/right trees: depth runs along x, leaves are stacked along y.
        func placeHorizontal(_ node: MindNode, depth: Int, direction: CGFloat, cursor: inout CGFloat, touched: inout [UUID]) -> CGFloat {
            let kids = visible(node)
            let y: CGFloat
            if kids.isEmpty {
                y = cursor + h / 2
                cursor += h + Self.verticalGap
            } else {
                var ys: [CGFloat] = []
                for kid in kids {
                    ys.append(placeHorizontal(kid, depth: depth + 1, direction: direction, cursor: &cursor, touched: &touched))
                }
                y = ((ys.first ?? 0) + (ys.last ?? 0)) / 2
            }
            centers[node.id] = CGPoint(x: direction * CGFloat(depth) * (w + Self.horizontalGap), y: y)
            touched.append(node.id)
            return y
        }

        // Top-down tree: depth runs along y, leaves are laid out along x.
        func placeVertical(_ node: MindNode, depth: Int, cursor: inout CGFloat) -> CGFloat {
            let kids = visible(node)
            let x: CGFloat
            if kids.isEmpty {
                x = cursor + w / 2
                cursor += w + Self.siblingGap
            } else {
                var xs: [CGFloat] = []
                for kid in kids {
                    xs.append(placeVertical(kid, depth: depth + 1, cursor: &cursor))
                }
                x = ((xs.first ?? 0) + (xs.last ?? 0)) / 2
            }
            centers[node.id] = CGPoint(x: x, y: CGFloat(depth) * (h + Self.levelGap))
            return x
        }

        // Radial: each subtree gets an angular wedge proportional to its leaf count.
        func placeRadial(_ node: MindNode, depth: Int, from start: CGFloat, to end: CGFloat) {
            let angle = (start + end) / 2
            let radius = CGFloat(depth) * Self.ringGap
            centers[node.id] = CGPoint(x: radius * cos(angle), y: radius * sin(angle))
            let kids = visible(node)
            guard !kids.isEmpty else { return }
            let total = CGFloat(kids.reduce(0) { $0 + leafCount($1) })
            var cursor = start
            for kid in kids {
                let span = (end - start) * CGFloat(leafCount(kid)) / total
                placeRadial(kid, depth: depth + 1, from: cursor, to: cursor + span)
                cursor += span
            }
        }

        switch style {
        case .rightward:
            var cursor: CGFloat = 0
            var touched: [UUID] = []
            _ = placeHorizontal(root, depth: 0, direction: 1, cursor: &cursor, touched: &touched)

        case .balanced:
            centers[root.id] = .zero
            let kids = visible(root)
            let rightCount = (kids.count + 1) / 2
            for (side, group) in [(CGFloat(1), Array(kids.prefix(rightCount))), (CGFloat(-1), Array(kids.dropFirst(rightCount)))] {
                guard !group.isEmpty else { continue }
                var cursor: CGFloat = 0
                var touched: [UUID] = []
                var ys: [CGFloat] = []
                for kid in group {
                    ys.append(placeHorizontal(kid, depth: 1, direction: side, cursor: &cursor, touched: &touched))
                }
                // Center each side's block vertically on the root.
                let mid = ((ys.first ?? 0) + (ys.last ?? 0)) / 2
                for id in touched { centers[id]?.y -= mid }
            }

        case .downward:
            var cursor: CGFloat = 0
            _ = placeVertical(root, depth: 0, cursor: &cursor)

        case .radial:
            placeRadial(root, depth: 0, from: -.pi, to: .pi)
        }

        // Normalize so the top-left of the content sits at `padding`.
        let minX = centers.values.map { $0.x - w / 2 }.min() ?? 0
        let minY = centers.values.map { $0.y - h / 2 }.min() ?? 0
        let maxX = centers.values.map { $0.x + w / 2 }.max() ?? 0
        let maxY = centers.values.map { $0.y + h / 2 }.max() ?? 0
        let shift = CGPoint(x: Self.padding - minX, y: Self.padding - minY)
        func point(_ id: UUID) -> CGPoint {
            let c = centers[id] ?? .zero
            return CGPoint(x: c.x + shift.x, y: c.y + shift.y)
        }

        /// Point on the node rectangle's border facing `other`.
        func anchor(_ a: CGPoint, toward b: CGPoint) -> CGPoint {
            let dx = b.x - a.x, dy = b.y - a.y
            let sx = dx == 0 ? CGFloat.infinity : (w / 2) / abs(dx)
            let sy = dy == 0 ? CGFloat.infinity : (h / 2) / abs(dy)
            let scale = min(sx, sy)
            guard scale.isFinite else { return a }
            return CGPoint(x: a.x + dx * scale, y: a.y + dy * scale)
        }

        var placed: [Placed] = []
        var edges: [Edge] = []
        func collect(_ node: MindNode, depth: Int) {
            let center = point(node.id)
            placed.append(Placed(node: node, depth: depth, center: center))
            for kid in visible(node) {
                let kidCenter = point(kid.id)
                let edge: Edge
                switch style {
                case .rightward, .balanced:
                    let goesRight = kidCenter.x >= center.x
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: CGPoint(x: center.x + (goesRight ? w / 2 : -w / 2), y: center.y),
                                to: CGPoint(x: kidCenter.x + (goesRight ? -w / 2 : w / 2), y: kidCenter.y),
                                depth: depth, curve: .horizontal)
                case .downward:
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: CGPoint(x: center.x, y: center.y + h / 2),
                                to: CGPoint(x: kidCenter.x, y: kidCenter.y - h / 2),
                                depth: depth, curve: .vertical)
                case .radial:
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: anchor(center, toward: kidCenter),
                                to: anchor(kidCenter, toward: center),
                                depth: depth, curve: .straight)
                }
                edges.append(edge)
                collect(kid, depth: depth + 1)
            }
        }
        collect(root, depth: 0)

        self.placed = placed
        self.edges = edges
        self.size = CGSize(width: maxX - minX + 2 * Self.padding, height: maxY - minY + 2 * Self.padding)
    }
}
