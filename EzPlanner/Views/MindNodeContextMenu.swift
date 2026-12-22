//
//  MindNodeContextMenu.swift
//  EzPlanner
//
//  Right-click menu for a mind map node (used by the canvas and the outline).
//

import EzPlannerKit
import SwiftUI

struct MindNodeContextMenu: View {
    @Binding var document: MindMapDocument
    @Binding var selection: Set<UUID>
    let node: MindNode
    /// Starts inline title editing; `nil` hides "Rename" (the outline is always editable).
    let onRename: (() -> Void)?
    let onFocus: () -> Void
    let onError: (String) -> Void

    /// Right-clicking a selected node acts on the whole selection; otherwise just on that node.
    private var targets: Set<UUID> {
        selection.contains(node.id) ? selection : [node.id]
    }

    private var targetNodes: [MindNode] {
        targets.compactMap { document.data.node(withID: $0) }
    }

    var body: some View {
        Button("Add Child", systemImage: "arrow.turn.down.right") {
            let created = targets.compactMap { document.data.addChild(to: $0) }
            if !created.isEmpty { selection = Set(created) }
        }
        Button("Add Sibling", systemImage: "plus") {
            let created = targets.compactMap { document.data.addSibling(after: $0) }
            if !created.isEmpty { selection = Set(created) }
        }
        if let onRename {
            Button("Rename", systemImage: "pencil") {
                selection = [node.id]
                onRename()
            }
        }

        Divider()

        let allDone = !targetNodes.isEmpty && targetNodes.allSatisfy(\.isDone)
        Button(allDone ? "Mark Not Done" : "Mark Done", systemImage: allDone ? "circle" : "checkmark.circle") {
            for id in targets { document.data.update(id) { $0.isDone = !allDone } }
        }
        if !node.children.isEmpty {
            Button(node.isCollapsed ? "Expand" : "Collapse",
                   systemImage: node.isCollapsed ? "plus.circle" : "minus.circle") {
                document.data.update(node.id) { $0.isCollapsed.toggle() }
            }
        }
        Button("Focus on This Node", systemImage: "scope", action: onFocus)

        Divider()

        colorMenu
        tagsMenu
        remindersMenu

        Divider()

        Button("Delete", systemImage: "trash", role: .destructive) {
            selection = document.data.remove(all: targets)
        }
        .disabled(targets == [document.data.root.id])
    }

    // MARK: Color

    private var colorMenu: some View {
        Menu("Color", systemImage: "paintpalette") {
            Button("Automatic") {
                for id in targets { document.data.update(id) { $0.colorHex = nil } }
            }
            Divider()
            ForEach(Array(PlannerPalette.colors.enumerated()), id: \.offset) { index, color in
                Button(PlannerPalette.names[index]) {
                    let hex = color.hexString
                    for id in targets { document.data.update(id) { $0.colorHex = hex } }
                }
            }
        }
    }

    // MARK: Tags

    private var tagsMenu: some View {
        Menu("Tags", systemImage: "tag") {
            let tags = document.data.tagCounts
            if tags.isEmpty {
                Text("No tags yet — add one in the inspector")
            } else {
                ForEach(tags, id: \.tag) { entry in
                    Toggle("#\(entry.tag)", isOn: Binding(
                        get: { !targetNodes.isEmpty && targetNodes.allSatisfy { $0.tags.contains(entry.tag) } },
                        set: { enabled in
                            for id in targets {
                                document.data.update(id) {
                                    if enabled {
                                        if !$0.tags.contains(entry.tag) { $0.tags.append(entry.tag) }
                                    } else {
                                        $0.tags.removeAll { $0 == entry.tag }
                                    }
                                }
                            }
                        }
                    ))
                }
                Divider()
                Button("Clear Tags") {
                    for id in targets { document.data.update(id) { $0.tags = [] } }
                }
                .disabled(targetNodes.allSatisfy { $0.tags.isEmpty })
            }
        }
    }

    // MARK: Reminders

    private var remindersMenu: some View {
        Menu("Reminders", systemImage: "bell") {
            Button(targetNodes.contains { $0.reminderID != nil } ? "Update in Reminders" : "Add to Reminders",
                   systemImage: "bell.badge") {
                push(targetNodes)
            }
            if targetNodes.contains(where: { $0.reminderID != nil }) {
                Button("Remove from Reminders", systemImage: "bell.slash", role: .destructive) {
                    remove(targetNodes)
                }
            }
        }
    }

    private func push(_ nodes: [MindNode]) {
        Task {
            for node in nodes {
                do {
                    let id = try await RemindersManager.shared.upsert(
                        identifier: node.reminderID,
                        title: node.title,
                        notes: node.notes,
                        due: node.dueDate,
                        completed: node.isDone
                    )
                    document.data.update(node.id) { $0.reminderID = id }
                } catch {
                    onError(error.localizedDescription)
                    return
                }
            }
        }
    }

    private func remove(_ nodes: [MindNode]) {
        Task {
            for node in nodes {
                guard let reminderID = node.reminderID else { continue }
                do {
                    try await RemindersManager.shared.remove(identifier: reminderID)
                    document.data.update(node.id) { $0.reminderID = nil }
                } catch {
                    onError(error.localizedDescription)
                    return
                }
            }
        }
    }
}
