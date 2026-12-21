//
//  MindMapEditorView.swift
//  EzPlanner
//
//  Hosts the mind map, switching between canvas and outline presentations.
//

import SwiftUI

struct MindMapEditorView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case mindMap = "Mind Map"
        case outline = "Outline"
        var id: Self { self }
    }

    @Binding var document: MindMapDocument

    @State private var mode: Mode = .mindMap
    @State private var selection: UUID?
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
        if focusMode, let selection {
            return Set(document.data.path(to: selection))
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
                MindMapCanvasView(document: $document, selection: $selection, zoom: zoom,
                                  emphasized: emphasized, isSearch: isSearching)
            case .outline:
                MindMapOutlineView(document: $document, selection: $selection, emphasized: emphasized)
            }
        }
        .frame(minWidth: 520, minHeight: 360)
        .searchable(text: $searchText, prompt: "Search nodes or #tags")
        .inspector(isPresented: $showInspector) {
            MindNodeInspector(document: $document, nodeID: selection ?? document.data.root.id,
                              onSearchTag: { searchText = "#\($0)" },
                              onError: { errorMessage = $0 })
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
                    .disabled(selection == nil || selection == document.data.root.id)
                    .help("Delete selected node (⌘⌫)")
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

    private func addChild() {
        let parent = selection ?? document.data.root.id
        if let new = document.data.addChild(to: parent) { selection = new }
    }

    private func addSibling() {
        let target = selection ?? document.data.root.id
        if let new = document.data.addSibling(after: target) { selection = new }
    }

    private func deleteSelected() {
        guard let id = selection else { return }
        selection = document.data.remove(id)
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
                    FontFamilyPicker(title: "Font", selection: binding(\.fontName),
                                     defaultLabel: document.data.style.fontName.map { "File Font (\($0))" } ?? "File Font (System)")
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
