//
//  MindMapLayout.swift
//  EzPlanner
//
//  Computes node positions for each mind map layout style. Nodes can have different sizes,
//  so each generation (column / row / ring) is spaced by its largest member.
//

import SwiftUI

public enum PlannerMetrics {
    /// Default corner radius for every node (mind map nodes and Gantt bars).
    public static let cornerRadius: CGFloat = 14
}

public enum PlannerPalette {
    public static let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .red]

    public static let names = ["Blue", "Purple", "Pink", "Orange", "Green", "Teal", "Indigo", "Red"]

    public static func color(_ index: Int) -> Color {
        colors[((index % colors.count) + colors.count) % colors.count]
    }

    /// A node's color: its custom color if set, otherwise the automatic color for its generation.
    public static func color(for node: MindNode, depth: Int) -> Color {
        node.colorHex.flatMap(Color.init(hex:)) ?? color(depth)
    }
}

/// The outline of a mind map node, honoring its chosen shape.
public struct NodeShapeView: InsettableShape {
    public var shape: NodeShape
    public var inset: CGFloat = 0

    public init(shape: NodeShape, inset: CGFloat = 0) {
        self.shape = shape
        self.inset = inset
    }

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        switch shape {
        case .rounded: return RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius).path(in: r)
        case .rectangle: return Rectangle().path(in: r)
        case .capsule: return Capsule().path(in: r)
        case .ellipse: return Ellipse().path(in: r)
        }
    }

    public func inset(by amount: CGFloat) -> NodeShapeView {
        var copy = self
        copy.inset += amount
        return copy
    }
}

public struct MindMapLayout {
    public static let padding: CGFloat = 40

    private static let horizontalGap: CGFloat = 80
    private static let verticalGap: CGFloat = 18
    private static let siblingGap: CGFloat = 24
    private static let levelGap: CGFloat = 70
    private static let ringGap: CGFloat = 250

    public enum Curve { case horizontal, vertical, straight }

    public struct Placed: Identifiable {
        public let node: MindNode
        public let depth: Int
        public let center: CGPoint
        public let size: CGSize
        public var id: UUID { node.id }
    }

    public struct Edge: Identifiable {
        public let parentID: UUID
        public let childID: UUID
        public let from: CGPoint
        public let to: CGPoint
        public let depth: Int
        public let curve: Curve
        public var id: UUID { childID }
    }

    public private(set) var placed: [Placed] = []
    public private(set) var edges: [Edge] = []
    public private(set) var size: CGSize = .zero

    public init(root: MindNode, style: MindMapLayoutStyle) {
        var centers: [UUID: CGPoint] = [:]
        var sizes: [UUID: CGSize] = [:]
        var maxWidth: [CGFloat] = []
        var maxHeight: [CGFloat] = []

        func visible(_ node: MindNode) -> [MindNode] { node.isCollapsed ? [] : node.children }

        func leafCount(_ node: MindNode) -> Int {
            let kids = visible(node)
            return kids.isEmpty ? 1 : kids.reduce(0) { $0 + leafCount($1) }
        }

        // Measure every visible node and the largest width/height per generation.
        func measure(_ node: MindNode, depth: Int) {
            let s = node.size
            sizes[node.id] = s
            if maxWidth.count <= depth {
                maxWidth.append(0)
                maxHeight.append(0)
            }
            maxWidth[depth] = max(maxWidth[depth], s.width)
            maxHeight[depth] = max(maxHeight[depth], s.height)
            for kid in visible(node) { measure(kid, depth: depth + 1) }
        }
        measure(root, depth: 0)

        func sizeOf(_ node: MindNode) -> CGSize { sizes[node.id] ?? MindNode.baseSize }

        /// Distance of each generation's center from the root's center, running left/right.
        var columnOffset: [CGFloat] = [0]
        for d in 1..<max(maxWidth.count, 1) {
            let previousEdge = columnOffset[d - 1] + maxWidth[d - 1] / 2
            columnOffset.append(previousEdge + Self.horizontalGap + maxWidth[d] / 2)
        }

        /// Same, running down.
        var rowOffset: [CGFloat] = [0]
        for d in 1..<max(maxHeight.count, 1) {
            let previousEdge = rowOffset[d - 1] + maxHeight[d - 1] / 2
            rowOffset.append(previousEdge + Self.levelGap + maxHeight[d] / 2)
        }

        /// Ring radius per generation for the radial layout.
        var ringRadius: [CGFloat] = [0]
        for d in 1..<max(maxWidth.count, 1) {
            let needed = (maxWidth[d - 1] + maxWidth[d]) / 2 + 40
            ringRadius.append(ringRadius[d - 1] + max(Self.ringGap, needed))
        }

        // Left/right trees: depth runs along x, leaves are stacked along y.
        func placeHorizontal(_ node: MindNode, depth: Int, direction: CGFloat, cursor: inout CGFloat, touched: inout [UUID]) -> CGFloat {
            let kids = visible(node)
            let height = sizeOf(node).height
            let y: CGFloat
            if kids.isEmpty {
                y = cursor + height / 2
                cursor += height + Self.verticalGap
            } else {
                var ys: [CGFloat] = []
                for kid in kids {
                    ys.append(placeHorizontal(kid, depth: depth + 1, direction: direction, cursor: &cursor, touched: &touched))
                }
                y = ((ys.first ?? 0) + (ys.last ?? 0)) / 2
            }
            centers[node.id] = CGPoint(x: direction * columnOffset[depth], y: y)
            touched.append(node.id)
            return y
        }

        // Top-down tree: depth runs along y, leaves are laid out along x.
        func placeVertical(_ node: MindNode, depth: Int, cursor: inout CGFloat) -> CGFloat {
            let kids = visible(node)
            let width = sizeOf(node).width
            let x: CGFloat
            if kids.isEmpty {
                x = cursor + width / 2
                cursor += width + Self.siblingGap
            } else {
                var xs: [CGFloat] = []
                for kid in kids {
                    xs.append(placeVertical(kid, depth: depth + 1, cursor: &cursor))
                }
                x = ((xs.first ?? 0) + (xs.last ?? 0)) / 2
            }
            centers[node.id] = CGPoint(x: x, y: rowOffset[depth])
            return x
        }

        // Radial: each subtree gets an angular wedge proportional to its leaf count.
        func placeRadial(_ node: MindNode, depth: Int, from start: CGFloat, to end: CGFloat) {
            let angle = (start + end) / 2
            let radius = ringRadius[depth]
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
        func frame(_ id: UUID) -> CGRect {
            let c = centers[id] ?? .zero
            let s = sizes[id] ?? MindNode.baseSize
            return CGRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height)
        }
        let frames = centers.keys.map(frame)
        let minX = frames.map(\.minX).min() ?? 0
        let minY = frames.map(\.minY).min() ?? 0
        let maxX = frames.map(\.maxX).max() ?? 0
        let maxY = frames.map(\.maxY).max() ?? 0
        let shift = CGPoint(x: Self.padding - minX, y: Self.padding - minY)
        func point(_ id: UUID) -> CGPoint {
            let c = centers[id] ?? .zero
            return CGPoint(x: c.x + shift.x, y: c.y + shift.y)
        }

        /// Point on a node rectangle's border facing `b`.
        func anchor(_ a: CGPoint, size s: CGSize, toward b: CGPoint) -> CGPoint {
            let dx = b.x - a.x, dy = b.y - a.y
            let sx = dx == 0 ? CGFloat.infinity : (s.width / 2) / abs(dx)
            let sy = dy == 0 ? CGFloat.infinity : (s.height / 2) / abs(dy)
            let scale = min(sx, sy)
            guard scale.isFinite else { return a }
            return CGPoint(x: a.x + dx * scale, y: a.y + dy * scale)
        }

        var placed: [Placed] = []
        var edges: [Edge] = []
        func collect(_ node: MindNode, depth: Int) {
            let center = point(node.id)
            let nodeSize = sizeOf(node)
            placed.append(Placed(node: node, depth: depth, center: center, size: nodeSize))
            for kid in visible(node) {
                let kidCenter = point(kid.id)
                let kidSize = sizeOf(kid)
                let edge: Edge
                switch style {
                case .rightward, .balanced:
                    let goesRight = kidCenter.x >= center.x
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: CGPoint(x: center.x + (goesRight ? nodeSize.width / 2 : -nodeSize.width / 2), y: center.y),
                                to: CGPoint(x: kidCenter.x + (goesRight ? -kidSize.width / 2 : kidSize.width / 2), y: kidCenter.y),
                                depth: depth, curve: .horizontal)
                case .downward:
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: CGPoint(x: center.x, y: center.y + nodeSize.height / 2),
                                to: CGPoint(x: kidCenter.x, y: kidCenter.y - kidSize.height / 2),
                                depth: depth, curve: .vertical)
                case .radial:
                    edge = Edge(parentID: node.id, childID: kid.id,
                                from: anchor(center, size: nodeSize, toward: kidCenter),
                                to: anchor(kidCenter, size: kidSize, toward: center),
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
