//
//  MindMapCanvasView.swift
//  EzPlanner
//
//  The two presentations of a mind map: a node canvas and an outline list.
//

import AppKit
import EzPlannerKit
import SwiftUI

// MARK: - Canvas

struct MindMapCanvasView: View {
    @Binding var document: MindMapDocument
    @Binding var selection: Set<UUID>
    @Binding var zoom: CGFloat
    /// Nodes drawn at full strength; everything else is dimmed. `nil` = no dimming.
    let emphasized: Set<UUID>?
    /// True when `emphasized` comes from a search (matches get an accent outline).
    let isSearch: Bool
    let onDelete: () -> Void
    let onFocusNode: (UUID) -> Void
    let onError: (String) -> Void

    @State private var editingID: UUID?
    @FocusState private var focusedID: UUID?
    /// Focus for the canvas itself, so the Delete key reaches it.
    @FocusState private var canvasFocused: Bool
    @State private var pinchBase: CGFloat?

    private let zoomRange: ClosedRange<CGFloat> = 0.4...2.5

    // Used to scroll a keyboard-selected node into view.
    @State private var scrollPosition = ScrollPosition()
    @State private var visibleRect: CGRect = .zero

    /// Arrow-key navigation with a single node selected:
    /// → first child (expanding if collapsed), ← parent, ↑ previous sibling, ↓ next sibling.
    /// With nothing selected, any arrow selects the root. Returns false if the key wasn't used.
    private func navigate(_ key: KeyEquivalent) -> Bool {
        guard selection.count <= 1, editingID == nil else { return false }
        guard let id = selection.first, let node = document.data.node(withID: id) else {
            selection = [document.data.root.id]
            return true
        }
        let parent = document.data.parent(of: id)
        let siblings = parent?.children ?? []
        let index = siblings.firstIndex { $0.id == id }

        let target: UUID?
        switch key {
        case .rightArrow:
            if node.isCollapsed && !node.children.isEmpty {
                document.data.update(id) { $0.isCollapsed = false }
            }
            target = node.children.first?.id
        case .leftArrow:
            target = parent?.id
        case .upArrow:
            target = index.flatMap { $0 > 0 ? siblings[$0 - 1].id : nil }
        case .downArrow:
            target = index.flatMap { $0 + 1 < siblings.count ? siblings[$0 + 1].id : nil }
        default:
            target = nil
        }
        if let target { selection = [target] }
        return true
    }

    /// Scrolls so the node is fully visible, centering it if it isn't.
    private func reveal(_ id: UUID, in layout: MindMapLayout) {
        guard let item = layout.placed.first(where: { $0.id == id }), visibleRect.width > 0 else { return }
        let frame = CGRect(x: panMargin + (item.center.x - item.size.width / 2) * zoom,
                           y: panMargin + (item.center.y - item.size.height / 2) * zoom,
                           width: item.size.width * zoom,
                           height: item.size.height * zoom)
        guard !visibleRect.insetBy(dx: 24, dy: 24).contains(frame) else { return }
        scrollPosition.scrollTo(x: max(0, frame.midX - visibleRect.width / 2),
                                y: max(0, frame.midY - visibleRect.height / 2))
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = pinchBase ?? zoom
                pinchBase = base
                zoom = min(zoomRange.upperBound, max(zoomRange.lowerBound, base * value.magnification))
            }
            .onEnded { _ in pinchBase = nil }
    }

    // Dragging empty space draws a selection box. Moving around is done with the
    // trackpad (two fingers) or mouse wheel (shift+wheel for sideways), via ScrollView.
    @State private var marquee: CGRect?
    @State private var marqueeBase: Set<UUID> = []

    /// Extra empty room around the map so it can be scrolled freely past its edges.
    private let panMargin: CGFloat = 400

    private var extendsSelection: Bool {
        NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command)
    }

    private func marqueeGesture(layout: MindMapLayout) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if marquee == nil {
                    marqueeBase = extendsSelection ? selection : []
                    editingID = nil
                    canvasFocused = true
                }
                let rect = CGRect(x: min(value.startLocation.x, value.location.x),
                                  y: min(value.startLocation.y, value.location.y),
                                  width: abs(value.location.x - value.startLocation.x),
                                  height: abs(value.location.y - value.startLocation.y))
                marquee = rect

                // Node frames in this view's coordinates (content is scaled by zoom and inset by panMargin).
                let hits = layout.placed.filter { item in
                    CGRect(x: panMargin + (item.center.x - item.size.width / 2) * zoom,
                           y: panMargin + (item.center.y - item.size.height / 2) * zoom,
                           width: item.size.width * zoom,
                           height: item.size.height * zoom).intersects(rect)
                }.map(\.id)
                selection = marqueeBase.union(hits)
            }
            .onEnded { _ in marquee = nil }
    }

    var body: some View {
        let layout = MindMapLayout(root: document.data.root, style: document.data.layout)
        let nodesByID = Dictionary(uniqueKeysWithValues: layout.placed.map { ($0.id, $0.node) })

        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                ForEach(layout.edges) { edge in
                    edgePath(edge)
                        // A connector takes the color of the node it leads to.
                        .stroke((nodesByID[edge.childID].map { PlannerPalette.color(for: $0, depth: edge.depth) }
                                 ?? PlannerPalette.color(edge.depth)).opacity(0.6), lineWidth: 2)
                        .opacity(edgeOpacity(edge))
                }

                ForEach(layout.placed) { item in
                    nodeView(item.node, depth: item.depth)
                        .frame(width: item.size.width, height: item.size.height)
                        .position(item.center)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .scaleEffect(zoom, anchor: .topLeading)
            .frame(width: layout.size.width * zoom, height: layout.size.height * zoom, alignment: .topLeading)
            .padding(panMargin)
            .overlay(alignment: .topLeading) {
                if let marquee {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.12))
                        .overlay(Rectangle().strokeBorder(Color.accentColor, lineWidth: 1))
                        .frame(width: marquee.width, height: marquee.height)
                        .offset(x: marquee.minX, y: marquee.minY)
                        .allowsHitTesting(false)
                }
            }
            .background(
                // Empty space: tap clears selection, drag draws a selection box.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if !extendsSelection { selection = [] }
                        editingID = nil
                        canvasFocused = true
                    }
                    .gesture(marqueeGesture(layout: layout))
            )
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: CGRect.self) { $0.visibleRect } action: { _, newValue in
            visibleRect = newValue
        }
        .onChange(of: selection) { _, newValue in
            if newValue.count == 1, let id = newValue.first { reveal(id, in: layout) }
        }
        .simultaneousGesture(pinchGesture)
        // Key handlers must come after .focusable(): they only fire on the focused view or its ancestors.
        .focusable()
        .focused($canvasFocused)
        .focusEffectDisabled()
        // Arrow keys move through the tree (single selection only; also applies in focus mode).
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            return navigate(press.key) ? .handled : .ignored
        }
        // Delete / forward-delete removes the selection immediately. A title being edited keeps its own Delete.
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in
            guard editingID == nil, !selection.isEmpty else { return .ignored }
            onDelete()
            return .handled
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
        let color = PlannerPalette.color(for: node, depth: depth)
        let isSelected = selection.contains(node.id)
        let isEmphasized = emphasized?.contains(node.id) ?? true
        let fontName = node.fontName ?? document.data.style.fontName
        // Default size grows with the node's size; an explicit font size wins.
        let fontSize = node.fontSize ?? (depth == 0 ? 16 : 13) * min(node.sizeScale, 1.8)
        let font = plannerFont(fontName, size: fontSize,
                               weight: node.isBold ? .bold : (depth == 0 ? .semibold : .regular),
                               italic: node.isItalic)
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
                        .underline(node.isUnderlined)
                        .lineLimit(node.tags.isEmpty ? max(2, Int((2 * node.sizeScale).rounded())) : max(1, Int(node.sizeScale.rounded())))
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
        // Ellipses need more room so text stays inside the curve.
        .padding(.horizontal, node.shape == .ellipse ? 24 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            NodeShapeView(shape: node.shape)
                .fill(depth == 0 ? color : color.opacity(0.18))
        )
        .overlay(
            NodeShapeView(shape: node.shape)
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
        .contentShape(NodeShapeView(shape: node.shape))
        .contextMenu {
            MindNodeContextMenu(
                document: $document,
                selection: $selection,
                node: node,
                onRename: {
                    editingID = node.id
                    focusedID = node.id
                },
                onFocus: { onFocusNode(node.id) },
                onError: onError
            )
        }
        .onTapGesture(count: 2) {
            selection = [node.id]
            editingID = node.id
            focusedID = node.id
        }
        .onTapGesture {
            if extendsSelection {
                // Shift/⌘-click adds or removes a node from the selection.
                if selection.contains(node.id) { selection.remove(node.id) } else { selection.insert(node.id) }
            } else {
                selection = [node.id]
            }
            editingID = nil
            canvasFocused = true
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
    @Binding var selection: Set<UUID>
    let emphasized: Set<UUID>?
    let onDelete: () -> Void
    let onFocusNode: (UUID) -> Void
    let onError: (String) -> Void

    var body: some View {
        let rows = document.data.flattened(respectCollapse: true)

        // List handles Shift/⌘-click and Shift+arrow multi-selection natively.
        List(selection: $selection) {
            ForEach(rows, id: \.node.id) { row in
                outlineRow(row.node, depth: row.depth)
                    .opacity(emphasized?.contains(row.node.id) ?? true ? 1 : 0.3)
                    .tag(row.node.id)
                    .contextMenu {
                        MindNodeContextMenu(
                            document: $document,
                            selection: $selection,
                            node: row.node,
                            onRename: nil,
                            onFocus: { onFocusNode(row.node.id) },
                            onError: onError
                        )
                    }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand(perform: onDelete)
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
                .font(plannerFont(fontName, size: node.fontSize ?? (depth == 0 ? 16 : 13),
                                  weight: node.isBold ? .bold : (depth == 0 ? .semibold : .regular),
                                  italic: node.isItalic))
                .strikethrough(node.isDone)
                .underline(node.isUnderlined)
                .onSubmit {
                    // Return adds a sibling, like most outliners.
                    if let new = document.data.addSibling(after: node.id) { selection = [new] }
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
