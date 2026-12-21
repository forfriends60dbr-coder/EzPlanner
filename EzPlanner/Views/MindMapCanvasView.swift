//
//  MindMapCanvasView.swift
//  EzPlanner
//
//  The two presentations of a mind map: a node canvas and an outline list.
//

import SwiftUI

// MARK: - Canvas

struct MindMapCanvasView: View {
    @Binding var document: MindMapDocument
    @Binding var selection: UUID?
    let zoom: CGFloat
    /// Nodes drawn at full strength; everything else is dimmed. `nil` = no dimming.
    let emphasized: Set<UUID>?
    /// True when `emphasized` comes from a search (matches get an accent outline).
    let isSearch: Bool

    @State private var editingID: UUID?
    @FocusState private var focusedID: UUID?

    // Free panning: drag empty space to move the canvas on both axes.
    // (Two-finger trackpad scrolling is handled natively by ScrollView.)
    @State private var scrollPosition = ScrollPosition()
    @State private var scrollOffset: CGPoint = .zero
    @State private var panStart: CGPoint?

    /// Extra empty room around the map so it can be moved freely past its edges.
    private let panMargin: CGFloat = 400

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = panStart ?? scrollOffset
                panStart = start
                scrollPosition.scrollTo(x: max(0, start.x - value.translation.width),
                                        y: max(0, start.y - value.translation.height))
            }
            .onEnded { _ in panStart = nil }
    }

    var body: some View {
        let layout = MindMapLayout(root: document.data.root, style: document.data.layout)

        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                ForEach(layout.edges) { edge in
                    edgePath(edge)
                        .stroke(PlannerPalette.color(edge.depth).opacity(0.6), lineWidth: 2)
                        .opacity(edgeOpacity(edge))
                }

                ForEach(layout.placed) { item in
                    nodeView(item.node, depth: item.depth)
                        .frame(width: MindMapLayout.nodeSize.width, height: MindMapLayout.nodeSize.height)
                        .position(item.center)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .scaleEffect(zoom, anchor: .topLeading)
            .frame(width: layout.size.width * zoom, height: layout.size.height * zoom, alignment: .topLeading)
            .padding(panMargin)
            .background(
                // Empty space: tap clears selection, drag pans.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selection = nil
                        editingID = nil
                    }
                    .gesture(panGesture)
            )
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, newValue in
            scrollOffset = newValue
        }
        .background(.background)
        .animation(.easeInOut(duration: 0.25), value: emphasized)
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

    private func edgeOpacity(_ edge: MindMapLayout.Edge) -> Double {
        guard let emphasized else { return 1 }
        if isSearch { return emphasized.contains(edge.childID) ? 1 : 0.15 }
        return emphasized.contains(edge.parentID) && emphasized.contains(edge.childID) ? 1 : 0.15
    }

    @ViewBuilder
    private func nodeView(_ node: MindNode, depth: Int) -> some View {
        let color = PlannerPalette.color(depth)
        let isSelected = selection == node.id
        let isEmphasized = emphasized?.contains(node.id) ?? true
        let fontName = node.fontName ?? document.data.style.fontName
        let font = plannerFont(fontName, size: depth == 0 ? 16 : 13, weight: depth == 0 ? .semibold : .regular)
        let highlightsMatch = isSearch && isEmphasized

        HStack(spacing: 6) {
            if node.isDone {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(depth == 0 ? .white : color)
            }
            VStack(spacing: 1) {
                if editingID == node.id {
                    TextField("Title", text: titleBinding(node.id))
                        .textFieldStyle(.plain)
                        .focused($focusedID, equals: node.id)
                        .onSubmit { editingID = nil }
                } else {
                    Text(node.title.isEmpty ? "Untitled" : node.title)
                        .strikethrough(node.isDone)
                        .lineLimit(node.tags.isEmpty ? 2 : 1)
                }
                if !node.tags.isEmpty {
                    Text(node.tags.map { "#\($0)" }.joined(separator: " "))
                        .font(.caption2)
                        .lineLimit(1)
                        .opacity(0.75)
                }
            }
            if node.reminderID != nil {
                Image(systemName: "bell.fill").font(.caption)
            }
        }
        .font(font)
        .foregroundStyle(depth == 0 ? Color.white : Color.primary)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                .fill(depth == 0 ? color : color.opacity(0.18))
        )
        .overlay(
            RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                .strokeBorder(
                    isSelected ? Color.accentColor : (highlightsMatch ? Color.yellow : color.opacity(0.6)),
                    lineWidth: isSelected || highlightsMatch ? 3 : 1.5
                )
        )
        .overlay(alignment: .trailing) {
            if !node.children.isEmpty && document.data.layout != .radial {
                collapseButton(node, color: color)
            }
        }
        .opacity(isEmphasized ? 1 : 0.22)
        .contentShape(RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius))
        .onTapGesture(count: 2) {
            selection = node.id
            editingID = node.id
            focusedID = node.id
        }
        .onTapGesture {
            selection = node.id
            editingID = nil
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(node.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func collapseButton(_ node: MindNode, color: Color) -> some View {
        Button {
            document.data.update(node.id) { $0.isCollapsed.toggle() }
        } label: {
            Image(systemName: node.isCollapsed ? "plus.circle.fill" : "minus.circle.fill")
                .foregroundStyle(color)
                .background(Circle().fill(.background))
        }
        .buttonStyle(.plain)
        .offset(x: 11)
        .help(node.isCollapsed ? "Expand" : "Collapse")
    }

    private func titleBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { document.data.node(withID: id)?.title ?? "" },
            set: { newValue in document.data.update(id) { $0.title = newValue } }
        )
    }
}

// MARK: - Outline

struct MindMapOutlineView: View {
    @Binding var document: MindMapDocument
    @Binding var selection: UUID?
    let emphasized: Set<UUID>?

    var body: some View {
        let rows = document.data.flattened(respectCollapse: true)

        List(selection: $selection) {
            ForEach(rows, id: \.node.id) { row in
                outlineRow(row.node, depth: row.depth)
                    .opacity(emphasized?.contains(row.node.id) ?? true ? 1 : 0.3)
                    .tag(row.node.id)
            }
        }
        .listStyle(.inset)
    }

    private func outlineRow(_ node: MindNode, depth: Int) -> some View {
        let fontName = node.fontName ?? document.data.style.fontName

        return HStack(spacing: 8) {
            Color.clear.frame(width: CGFloat(depth) * 22, height: 1)

            // Disclosure
            if node.children.isEmpty {
                Color.clear.frame(width: 14)
            } else {
                Button {
                    document.data.update(node.id) { $0.isCollapsed.toggle() }
                } label: {
                    Image(systemName: node.isCollapsed ? "chevron.right" : "chevron.down")
                        .frame(width: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(node.isCollapsed ? "Expand" : "Collapse")
            }

            Button {
                document.data.update(node.id) { $0.isDone.toggle() }
            } label: {
                Image(systemName: node.isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(node.isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(node.isDone ? "Mark not done" : "Mark done")

            TextField("Title", text: titleBinding(node.id))
                .textFieldStyle(.plain)
                .font(plannerFont(fontName, size: depth == 0 ? 16 : 13, weight: depth == 0 ? .semibold : .regular))
                .strikethrough(node.isDone)
                .onSubmit {
                    // Return adds a sibling, like most outliners.
                    selection = document.data.addSibling(after: node.id)
                }

            ForEach(node.tags, id: \.self) { tag in
                Text("#\(tag)")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            }
            if let due = node.dueDate {
                Text(due, format: .dateTime.month().day())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if node.reminderID != nil {
                Image(systemName: "bell.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Has reminder")
            }
        }
        .padding(.vertical, 2)
    }

    private func titleBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { document.data.node(withID: id)?.title ?? "" },
            set: { newValue in document.data.update(id) { $0.title = newValue } }
        )
    }
}
