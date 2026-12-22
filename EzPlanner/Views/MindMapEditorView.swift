//
//  MindMapEditorView.swift
//  EzPlanner
//
//  Hosts the mind map, switching between canvas and outline presentations.
//

import AppKit
import EzPlannerKit
import SwiftUI

struct MindMapEditorView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case mindMap = "Mind Map"
        case outline = "Outline"
        var id: Self { self }
    }

    @Binding var document: MindMapDocument

    @State private var mode: Mode = .mindMap
    @State private var selection: Set<UUID> = []
    @State private var showInspector = true
    @State private var showStyle = false
    @State private var focusMode = false
    @State private var searchText = ""
    @State private var zoom: CGFloat = 1
    @State private var errorMessage: String?

    /// Nodes to keep at full strength. A search takes precedence over focus mode.
    private var emphasized: Set<UUID>? {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            return Set(document.data.allNodes.filter { $0.matches(query) }.map(\.id))
        }
        if focusMode, !selection.isEmpty {
            // Selected nodes plus every predecessor up to the root.
            return selection.reduce(into: Set<UUID>()) { $0.formUnion(document.data.path(to: $1)) }
        }
        return nil
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        Group {
            switch mode {
            case .mindMap:
                MindMapCanvasView(document: $document, selection: $selection, zoom: $zoom,
                                  emphasized: emphasized, isSearch: isSearching,
                                  onDelete: deleteSelected, onFocusNode: focus, onError: { errorMessage = $0 })
            case .outline:
                MindMapOutlineView(document: $document, selection: $selection, emphasized: emphasized,
                                   onDelete: deleteSelected, onFocusNode: focus, onError: { errorMessage = $0 })
            }
        }
        .frame(minWidth: 520, minHeight: 360)
        .searchable(text: $searchText, prompt: "Search nodes or #tags")
        // ⌘A (Edit ▸ Select All). While a title is being edited, the text field handles it first.
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            selection = Set(document.data.flattened(respectCollapse: true).map(\.node.id))
        }
        .inspector(isPresented: $showInspector) {
            Group {
                if selection.count > 1 {
                    MultiNodeInspector(document: $document, selection: selection)
                } else {
                    MindNodeInspector(document: $document, nodeID: selection.first ?? document.data.root.id,
                                      onSearchTag: { searchText = "#\($0)" },
                                      onError: { errorMessage = $0 })
                }
            }
            .inspectorColumnWidth(min: 240, ideal: 290, max: 380)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Switch between mind map and outline")
            }
            ToolbarItemGroup {
                Button("Add Child", systemImage: "arrow.turn.down.right", action: addChild)
                    .keyboardShortcut("n", modifiers: [.command, .option])
                    .help("Add child (⌥⌘N)")
                Button("Add Sibling", systemImage: "plus", action: addSibling)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Add sibling (⌘↩)")
                Button("Delete", systemImage: "trash", action: deleteSelected)
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(selection.isEmpty || selection == [document.data.root.id])
                    .help("Delete selected nodes (⌘⌫)")
            }
            ToolbarItemGroup {
                Toggle("Focus Mode", systemImage: "scope", isOn: $focusMode)
                    .toggleStyle(.button)
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                    .help("Highlight the selected node and its predecessors (⇧⌘F)")
                tagsMenu
            }
            if mode == .mindMap {
                ToolbarItemGroup {
                    layoutMenu
                    Button("Zoom Out", systemImage: "minus.magnifyingglass") { zoom = max(0.4, zoom - 0.15) }
                        .keyboardShortcut("-", modifiers: .command)
                    Button("Zoom In", systemImage: "plus.magnifyingglass") { zoom = min(2.5, zoom + 0.15) }
                        .keyboardShortcut("=", modifiers: .command)
                }
            }
            ToolbarItemGroup {
                Button("Style", systemImage: "paintpalette") { showStyle.toggle() }
                    .help("Appearance and font for this file")
                    .popover(isPresented: $showStyle) {
                        Form { FileStyleControls(style: $document.data.style) }
                            .formStyle(.grouped)
                            .frame(width: 320)
                            .padding(8)
                    }
                Button("Refresh Reminders", systemImage: "arrow.triangle.2.circlepath", action: syncCompletion)
                    .help("Pull completion state from Apple Reminders")
                Button("Inspector", systemImage: "sidebar.trailing") { showInspector.toggle() }
            }
        }
        .task { syncCompletion() }
        .alert("Reminders", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .plannerAppearance(document.data.style.appearance)
    }

    // MARK: Toolbar menus

    private var layoutMenu: some View {
        Menu("Layout", systemImage: "square.grid.3x1.below.line.grid.1x2") {
            Picker("Layout", selection: $document.data.layout) {
                ForEach(MindMapLayoutStyle.allCases) { style in
                    Label(style.label, systemImage: style.symbol).tag(style)
                }
            }
            .pickerStyle(.inline)
        }
        .help("Change how nodes are arranged")
    }

    private var tagsMenu: some View {
        Menu("Tags", systemImage: "tag") {
            let tags = document.data.tagCounts
            if tags.isEmpty {
                Text("No tags yet")
            } else {
                ForEach(tags, id: \.tag) { entry in
                    Button("#\(entry.tag)  (\(entry.count))") { searchText = "#\(entry.tag)" }
                }
                Divider()
                Button("Clear Search") { searchText = "" }
                    .disabled(searchText.isEmpty)
            }
        }
        .help("Find nodes by tag")
    }

    // MARK: Actions

    /// Selected ids, or the root when nothing is selected.
    private var targets: [UUID] {
        selection.isEmpty ? [document.data.root.id] : Array(selection)
    }

    private func addChild() {
        let created = targets.compactMap { document.data.addChild(to: $0) }
        if !created.isEmpty { selection = Set(created) }
    }

    private func addSibling() {
        let created = targets.compactMap { document.data.addSibling(after: $0) }
        if !created.isEmpty { selection = Set(created) }
    }

    private func deleteSelected() {
        selection = document.data.remove(all: selection)
    }

    private func focus(on id: UUID) {
        selection = [id]
        focusMode = true
    }

    /// Marks nodes done/undone to match their linked reminders.
    private func syncCompletion() {
        for node in document.data.allNodes {
            guard let reminderID = node.reminderID,
                  let completed = RemindersManager.shared.isCompleted(identifier: reminderID),
                  completed != node.isDone else { continue }
            document.data.update(node.id) { $0.isDone = completed }
        }
    }
}

// MARK: - Inspector

/// Shown when several nodes are selected: bulk actions only.
struct MultiNodeInspector: View {
    @Binding var document: MindMapDocument
    let selection: Set<UUID>

    @State private var newTag = ""

    var body: some View {
        Form {
            Section("\(selection.count) nodes selected") {
                Button("Mark All Done", systemImage: "checkmark.circle") { setDone(true) }
                Button("Mark All Not Done", systemImage: "circle") { setDone(false) }
            }
            Section("Tags") {
                TextField("Add tag to all", text: $newTag)
                    .onSubmit(addTag)
            }
        }
        .formStyle(.grouped)
    }

    private func setDone(_ done: Bool) {
        for id in selection { document.data.update(id) { $0.isDone = done } }
    }

    private func addTag() {
        let tag = newTag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .lowercased()
        newTag = ""
        guard !tag.isEmpty else { return }
        for id in selection {
            document.data.update(id) { if !$0.tags.contains(tag) { $0.tags.append(tag) } }
        }
    }
}

struct MindNodeInspector: View {
    @Binding var document: MindMapDocument
    let nodeID: UUID
    let onSearchTag: (String) -> Void
    let onError: (String) -> Void

    @State private var newTag = ""

    var body: some View {
        if let node = document.data.node(withID: nodeID) {
            Form {
                Section("Node") {
                    TextField("Title", text: binding(\.title))
                    Toggle("Done", isOn: binding(\.isDone))
                }
                Section("Appearance") {
                    Picker("Shape", selection: binding(\.shape)) {
                        ForEach(NodeShape.allCases) { shape in
                            Label(shape.label, systemImage: shape.symbol).tag(shape)
                        }
                    }
                    HStack {
                        ColorPicker("Color", selection: Binding(
                            get: { node.colorHex.flatMap(Color.init(hex:)) ?? .accentColor },
                            set: { newColor in document.data.update(nodeID) { $0.colorHex = newColor.hexString } }
                        ), supportsOpacity: false)
                        Button("Automatic") {
                            document.data.update(nodeID) { $0.colorHex = nil }
                        }
                        .disabled(node.colorHex == nil)
                        .help("Use the automatic color for this node's generation")
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Size")
                            Spacer()
                            Text("\(Int((node.sizeScale * 100).rounded()))%").foregroundStyle(.secondary)
                        }
                        Slider(value: binding(\.sizeScale), in: MindNode.scaleRange, step: 0.1)
                            .accessibilityLabel("Node size")
                    }
                    FontFamilyPicker(title: "Font", selection: binding(\.fontName),
                                     defaultLabel: document.data.style.fontName.map { "File Font (\($0))" } ?? "File Font (System)")
                    Picker("Font Size", selection: binding(\.fontSize)) {
                        Text("Automatic").tag(Double?.none)
                        Divider()
                        ForEach([10, 12, 13, 14, 16, 18, 20, 24, 28, 32, 40, 48] as [Double], id: \.self) { size in
                            Text("\(Int(size)) pt").tag(Double?.some(size))
                        }
                    }
                    HStack {
                        Text("Font Style")
                        Spacer()
                        Toggle(isOn: binding(\.isBold)) { Image(systemName: "bold") }
                            .toggleStyle(.button)
                            .help("Bold")
                            .accessibilityLabel("Bold")
                        Toggle(isOn: binding(\.isItalic)) { Image(systemName: "italic") }
                            .toggleStyle(.button)
                            .help("Italic")
                            .accessibilityLabel("Italic")
                        Toggle(isOn: binding(\.isUnderlined)) { Image(systemName: "underline") }
                            .toggleStyle(.button)
                            .help("Underline")
                            .accessibilityLabel("Underline")
                    }
                    Button("Reset Appearance", systemImage: "arrow.counterclockwise") {
                        document.data.update(nodeID) {
                            $0.shape = .rounded
                            $0.colorHex = nil
                            $0.sizeScale = 1
                            $0.fontName = nil
                            $0.fontSize = nil
                            $0.isBold = false
                            $0.isItalic = false
                            $0.isUnderlined = false
                        }
                    }
                }
                Section("Tags") {
                    if !node.tags.isEmpty {
                        FlowLayout {
                            ForEach(node.tags, id: \.self) { tag in
                                tagChip(tag)
                            }
                        }
                    }
                    TextField("Add tag", text: $newTag)
                        .onSubmit(addTag)
                    Text("Click a tag to find every node that has it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Notes") {
                    TextEditor(text: binding(\.notes))
                        .frame(minHeight: 90)
                        .font(.body)
                }
                Section("Apple Reminders") {
                    Toggle("Due date", isOn: Binding(
                        get: { node.dueDate != nil },
                        set: { enabled in
                            document.data.update(nodeID) { $0.dueDate = enabled ? (Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now) : nil }
                        }
                    ))
                    if let due = node.dueDate {
                        DatePicker("Due", selection: Binding(
                            get: { due },
                            set: { newValue in document.data.update(nodeID) { $0.dueDate = newValue } }
                        ))
                    }
                    Button(node.reminderID == nil ? "Add to Reminders" : "Update Reminder",
                           systemImage: "bell.badge") {
                        push(node)
                    }
                    if node.reminderID != nil {
                        Button("Remove Reminder", systemImage: "bell.slash", role: .destructive) {
                            removeReminder(node)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No Selection", systemImage: "circle.dashed")
        }
    }

    private func tagChip(_ tag: String) -> some View {
        HStack(spacing: 2) {
            Button("#\(tag)") { onSearchTag(tag) }
                .buttonStyle(.plain)
                .help("Find nodes tagged #\(tag)")
            Button {
                document.data.update(nodeID) { $0.tags.removeAll { $0 == tag } }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove tag \(tag)")
        }
        .font(.callout)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.accentColor.opacity(0.18)))
    }

    private func addTag() {
        let tag = newTag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .lowercased()
        newTag = ""
        guard !tag.isEmpty else { return }
        document.data.update(nodeID) {
            if !$0.tags.contains(tag) { $0.tags.append(tag) }
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<MindNode, Value>) -> Binding<Value> {
        Binding(
            get: { document.data.node(withID: nodeID)![keyPath: keyPath] },
            set: { newValue in document.data.update(nodeID) { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func push(_ node: MindNode) {
        Task {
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
            }
        }
    }

    private func removeReminder(_ node: MindNode) {
        guard let reminderID = node.reminderID else { return }
        Task {
            do {
                try await RemindersManager.shared.remove(identifier: reminderID)
                document.data.update(node.id) { $0.reminderID = nil }
            } catch {
                onError(error.localizedDescription)
            }
        }
    }
}
