//
//  MindMapPreviewView.swift
//  EzPlannerQuickLook
//
//  Read-only rendering of a .ezmind file, scaled to fit the Quick Look window.
//

import EzPlannerKit
import SwiftUI

struct MindMapPreviewView: View {
    let data: MindMapData

    var body: some View {
        let layout = MindMapLayout(root: data.root, style: data.layout)
        let nodesByID = Dictionary(uniqueKeysWithValues: layout.placed.map { ($0.id, $0.node) })

        GeometryReader { proxy in
            // Fit the whole map in the window; never blow small maps up more than 1.5x.
            let fit = min(proxy.size.width / max(layout.size.width, 1),
                          proxy.size.height / max(layout.size.height, 1))
            let scale = min(max(fit, 0.1), 1.5)

            ZStack(alignment: .topLeading) {
                ForEach(layout.edges) { edge in
                    edgePath(edge)
                        .stroke((nodesByID[edge.childID].map { PlannerPalette.color(for: $0, depth: edge.depth) }
                                 ?? PlannerPalette.color(edge.depth)).opacity(0.6), lineWidth: 2)
                }
                ForEach(layout.placed) { item in
                    nodeView(item.node, depth: item.depth)
                        .frame(width: item.size.width, height: item.size.height)
                        .position(item.center)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .scaleEffect(scale, anchor: .center)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func edgePath(_ edge: MindMapLayout.Edge) -> Path {
        Path { path in
            path.move(to: edge.from)
            switch edge.curve {
            case .horizontal:
                let midX = (edge.from.x + edge.to.x) / 2
                path.addCurve(to: edge.to,
                              control1: CGPoint(x: midX, y: edge.from.y),
                              control2: CGPoint(x: midX, y: edge.to.y))
            case .vertical:
                let midY = (edge.from.y + edge.to.y) / 2
                path.addCurve(to: edge.to,
                              control1: CGPoint(x: edge.from.x, y: midY),
                              control2: CGPoint(x: edge.to.x, y: midY))
            case .straight:
                path.addLine(to: edge.to)
            }
        }
    }

    private func nodeView(_ node: MindNode, depth: Int) -> some View {
        let color = PlannerPalette.color(for: node, depth: depth)
        let fontSize = node.fontSize ?? (depth == 0 ? 16 : 13) * min(node.sizeScale, 1.8)
        let font = plannerFont(node.fontName ?? data.style.fontName, size: fontSize,
                               weight: node.isBold ? .bold : (depth == 0 ? .semibold : .regular),
                               italic: node.isItalic)

        return HStack(spacing: 6) {
            if node.isDone {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(depth == 0 ? .white : color)
            }
            VStack(spacing: 1) {
                Text(node.title.isEmpty ? "Untitled" : node.title)
                    .strikethrough(node.isDone)
                    .underline(node.isUnderlined)
                    .lineLimit(node.tags.isEmpty ? max(2, Int((2 * node.sizeScale).rounded())) : max(1, Int(node.sizeScale.rounded())))
                if !node.tags.isEmpty {
                    Text(node.tags.map { "#\($0)" }.joined(separator: " "))
                        .font(.caption2)
                        .lineLimit(1)
                        .opacity(0.75)
                }
            }
            // A collapsed node hides its children; show how many.
            if node.isCollapsed && !node.children.isEmpty {
                Text("+\(node.children.count)").font(.caption2.bold()).opacity(0.7)
            }
        }
        .font(font)
        .foregroundStyle(depth == 0 ? Color.white : Color.primary)
        .padding(.horizontal, node.shape == .ellipse ? 24 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(NodeShapeView(shape: node.shape).fill(depth == 0 ? color : color.opacity(0.18)))
        .overlay(NodeShapeView(shape: node.shape).strokeBorder(color.opacity(0.6), lineWidth: 1.5))
    }
}
