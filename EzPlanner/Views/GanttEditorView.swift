//
//  GanttEditorView.swift
//  EzPlanner
//
//  Gantt chart editor: draggable/resizable bars on a day timeline.
//

import AppKit
import EzPlannerKit
import SwiftUI

struct GanttEditorView: View {
    @Binding var document: GanttDocument

    @State private var selection: Set<UUID> = []
    @State private var showInspector = true
    @State private var showStyle = false
    @State private var dayWidth: CGFloat = 30
    @State private var errorMessage: String?

    private let rowHeight: CGFloat = 38

    // Dragging empty space draws a selection box. Moving around is done with the
    // trackpad (two fingers) or mouse wheel (shift+wheel for sideways), via ScrollView.
    @State private var marquee: CGRect?
    @State private var marqueeBase: Set<UUID> = []
    /// Focus for the chart itself, so the Delete key reaches it.
    @FocusState private var chartFocused: Bool
    @State private var pinchBase: CGFloat?

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = pinchBase ?? dayWidth
                pinchBase = base
                dayWidth = min(80, max(14, base * value.magnification))
            }
            .onEnded { _ in pinchBase = nil }
    }

    /// Extra empty room around the chart so it can be scrolled freely past its edges.
    private let panMargin: CGFloat = 400

    private var extendsSelection: Bool {
        NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command)
    }

    private func marqueeGesture(origin: Date) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if marquee == nil {
                    marqueeBase = extendsSelection ? selection : []
                    chartFocused = true
                }
                let rect = CGRect(x: min(value.startLocation.x, value.location.x),
                                  y: min(value.startLocation.y, value.location.y),
                                  width: abs(value.location.x - value.startLocation.x),
                                  height: abs(value.location.y - value.startLocation.y))
                marquee = rect

                // Bar frames in this view's coordinates (content is inset by panMargin).
                var hits: [UUID] = []
                for (index, task) in document.data.tasks.enumerated() {
                    let span = (calendar.dateComponents([.day], from: task.start, to: task.end).day ?? 0) + 1
                    let frame = CGRect(x: panMargin + CGFloat(dayIndex(task.start, from: origin)) * dayWidth,
                                       y: panMargin + headerHeight + CGFloat(index) * rowHeight + 5,
                                       width: CGFloat(max(1, span)) * dayWidth,
                                       height: rowHeight - 10)
                    if frame.intersects(rect) { hits.append(task.id) }
                }
                selection = marqueeBase.union(hits)
            }
            .onEnded { _ in marquee = nil }
    }

    /// Click on a bar: plain click selects just it (unless it's already part of a multi-selection); shift/⌘ toggles.
    private func select(_ id: UUID) {
        chartFocused = true
        if extendsSelection {
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        } else if !selection.contains(id) {
            selection = [id]
        }
    }

    private let headerHeight: CGFloat = 48
    private var calendar: Calendar { .current }

    // MARK: Timeline range

    private var origin: Date {
        let earliest = (document.data.tasks.map(\.start) + [calendar.startOfDay(for: .now)]).min() ?? .now
        return calendar.date(byAdding: .day, value: -3, to: calendar.startOfDay(for: earliest)) ?? earliest
    }

    private func dayIndex(_ date: Date, from origin: Date) -> Int {
        calendar.dateComponents([.day], from: origin, to: calendar.startOfDay(for: date)).day ?? 0
    }

    private func dayCount(from origin: Date) -> Int {
        let latest = (document.data.tasks.map(\.end) + [.now]).max() ?? .now
        return max(30, dayIndex(latest, from: origin) + 16)
    }

    // MARK: Body

    var body: some View {
        let origin = self.origin
        let count = dayCount(from: origin)
        let contentWidth = CGFloat(count) * dayWidth
        let contentHeight = headerHeight + CGFloat(max(document.data.tasks.count, 6)) * rowHeight + 20

        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: contentWidth, height: contentHeight)

                gridAndHeader(origin: origin, count: count, height: contentHeight)

                // Today marker
                let todayX = (CGFloat(dayIndex(.now, from: origin)) + 0.5) * dayWidth
                Rectangle()
                    .fill(Color.red.opacity(0.7))
                    .frame(width: 1.5, height: contentHeight - headerHeight)
                    .offset(x: todayX, y: headerHeight)
                    .allowsHitTesting(false)

                ForEach(Array(document.data.tasks.enumerated()), id: \.element.id) { index, task in
                    GanttBarView(
                        task: task,
                        originX: CGFloat(dayIndex(task.start, from: origin)) * dayWidth,
                        dayWidth: dayWidth,
                        rowHeight: rowHeight,
                        fontName: task.fontName ?? document.data.style.fontName,
                        isSelected: selection.contains(task.id),
                        onSelect: { select(task.id) },
                        onCommit: { start, end in
                            document.data.tasks[index].start = start
                            document.data.tasks[index].end = end
                        }
                    )
                    .offset(y: headerHeight + CGFloat(index) * rowHeight)
                    .contextMenu { barContextMenu(for: task) }
                }
            }
            .frame(width: contentWidth, height: contentHeight, alignment: .topLeading)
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
                        chartFocused = true
                    }
                    .gesture(marqueeGesture(origin: origin))
            )
        }
        .simultaneousGesture(pinchGesture)
        // Delete / forward-delete removes the selected tasks immediately.
        .focusable()
        .focused($chartFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in
            guard !selection.isEmpty else { return .ignored }
            deleteSelected()
            return .handled
        }
        .frame(minWidth: 560, minHeight: 360)
        .background(.background)
        // ⌘A (Edit ▸ Select All).
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            selection = Set(document.data.tasks.map(\.id))
        }
        .inspector(isPresented: $showInspector) {
            GanttTaskInspector(document: $document,
                               taskID: selection.count == 1 ? selection.first : nil,
                               selectedCount: selection.count) { errorMessage = $0 }
                .inspectorColumnWidth(min: 240, ideal: 280, max: 360)
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Add Task", systemImage: "plus", action: addTask)
                    .keyboardShortcut("n", modifiers: [.command, .option])
                Button("Delete", systemImage: "trash", action: deleteSelected)
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(selection.isEmpty)
            }
            ToolbarItemGroup {
                Button("Zoom Out", systemImage: "minus.magnifyingglass") { dayWidth = max(14, dayWidth - 6) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Zoom In", systemImage: "plus.magnifyingglass") { dayWidth = min(80, dayWidth + 6) }
                    .keyboardShortcut("=", modifiers: .command)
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

    // MARK: Grid + header

    private func gridAndHeader(origin: Date, count: Int, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<count, id: \.self) { day in
                let date = calendar.date(byAdding: .day, value: day, to: origin) ?? origin
                let isWeekend = calendar.isDateInWeekend(date)
                let dayOfMonth = calendar.component(.day, from: date)

                Rectangle()
                    .fill(isWeekend ? Color.secondary.opacity(0.08) : Color.clear)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Color.secondary.opacity(0.15)).frame(width: 0.5)
                    }
                    .frame(width: dayWidth, height: height)
                    .offset(x: CGFloat(day) * dayWidth)
                    .allowsHitTesting(false)

                VStack(spacing: 2) {
                    Text(dayOfMonth == 1 || day == 0
                         ? date.formatted(.dateTime.month(.abbreviated))
                         : " ")
                        .font(.caption2.bold())
                        .fixedSize()
                        .frame(width: dayWidth, alignment: .leading)
                    Text(date.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("\(dayOfMonth)")
                        .font(.caption)
                }
                .frame(width: dayWidth, height: headerHeight)
                .offset(x: CGFloat(day) * dayWidth)
                .allowsHitTesting(false)
            }
            Divider().offset(y: headerHeight).frame(width: CGFloat(count) * dayWidth)
        }
    }

    // MARK: Context menu

    /// Right-clicking a selected bar acts on the whole selection; otherwise just on that bar.
    @ViewBuilder
    private func barContextMenu(for task: GanttTask) -> some View {
        let targets: Set<UUID> = selection.contains(task.id) ? selection : [task.id]

        Button("Mark Complete", systemImage: "checkmark.circle") {
            for index in document.data.tasks.indices where targets.contains(document.data.tasks[index].id) {
                document.data.tasks[index].progress = 1
            }
        }
        Button("Reset Progress", systemImage: "arrow.counterclockwise") {
            for index in document.data.tasks.indices where targets.contains(document.data.tasks[index].id) {
                document.data.tasks[index].progress = 0
            }
        }
        Button("Duplicate", systemImage: "plus.square.on.square") {
            let copies = document.data.tasks.filter { targets.contains($0.id) }.map { original -> GanttTask in
                var copy = original
                copy.id = UUID()
                copy.reminderID = nil
                copy.title += " Copy"
                return copy
            }
            document.data.tasks.append(contentsOf: copies)
            selection = Set(copies.map(\.id))
        }

        Divider()

        Button("Delete", systemImage: "trash", role: .destructive) {
            document.data.tasks.removeAll { targets.contains($0.id) }
            selection = []
        }
    }

    // MARK: Actions

    private func addTask() {
        let day = calendar.startOfDay(for: .now)
        let start = document.data.tasks.last.flatMap { calendar.date(byAdding: .day, value: 1, to: $0.end) } ?? day
        let end = calendar.date(byAdding: .day, value: 2, to: start) ?? start
        let task = GanttTask(start: start, end: end, colorIndex: document.data.tasks.count)
        document.data.tasks.append(task)
        selection = [task.id]
    }

    private func deleteSelected() {
        document.data.tasks.removeAll { selection.contains($0.id) }
        selection = []
    }

    private func syncCompletion() {
        for index in document.data.tasks.indices {
            guard let reminderID = document.data.tasks[index].reminderID,
                  let completed = RemindersManager.shared.isCompleted(identifier: reminderID) else { continue }
            if completed {
                document.data.tasks[index].progress = 1
            } else if document.data.tasks[index].progress >= 1 {
                document.data.tasks[index].progress = 0.9
            }
        }
    }
}

// MARK: - Bar

private struct GanttBarView: View {
    let task: GanttTask
    let originX: CGFloat
    let dayWidth: CGFloat
    let rowHeight: CGFloat
    let fontName: String?
    let isSelected: Bool
    let onSelect: () -> Void
    let onCommit: (_ start: Date, _ end: Date) -> Void

    @State private var moveDays = 0
    @State private var resizeDays = 0

    private var calendar: Calendar { .current }

    private var spanDays: Int {
        max(1, (calendar.dateComponents([.day], from: task.start, to: task.end).day ?? 0) + 1)
    }

    var body: some View {
        let color = PlannerPalette.color(task.colorIndex)
        let width = CGFloat(max(1, spanDays + resizeDays)) * dayWidth
        let x = originX + CGFloat(moveDays) * dayWidth

        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                .fill(color.opacity(0.35))
            RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                .fill(color)
                .frame(width: width * task.progress)
            RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                .strokeBorder(isSelected ? Color.accentColor : color, lineWidth: isSelected ? 3 : 1)
        }
        .frame(width: width, height: rowHeight - 10)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 3)
                .onChanged { value in
                    onSelect()
                    moveDays = Int((value.translation.width / dayWidth).rounded())
                }
                .onEnded { _ in
                    shift(by: moveDays)
                    moveDays = 0
                }
        )
        .onTapGesture(perform: onSelect)
        .overlay(alignment: .trailing) {
            // Resize handle on the trailing edge.
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(width: 10)
                .overlay { Capsule().fill(.white.opacity(0.8)).frame(width: 3, height: 14) }
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            onSelect()
                            resizeDays = Int((value.translation.width / dayWidth).rounded())
                        }
                        .onEnded { _ in
                            resize(by: resizeDays)
                            resizeDays = 0
                        }
                )
        }
        .overlay(alignment: .leading) {
            Text(task.title)
                .font(plannerFont(fontName, size: 13))
                .lineLimit(1)
                .fixedSize()
                .offset(x: width + 8)
                .allowsHitTesting(false)
        }
        .offset(x: x, y: 5)
        .frame(height: rowHeight, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(task.title), \(Int(task.progress * 100)) percent complete")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func shift(by days: Int) {
        guard days != 0,
              let start = calendar.date(byAdding: .day, value: days, to: task.start),
              let end = calendar.date(byAdding: .day, value: days, to: task.end) else { return }
        onCommit(start, end)
    }

    private func resize(by days: Int) {
        guard days != 0 else { return }
        let newSpan = max(1, spanDays + days)
        guard let end = calendar.date(byAdding: .day, value: newSpan - 1, to: task.start) else { return }
        onCommit(task.start, end)
    }
}

// MARK: - Inspector

struct GanttTaskInspector: View {
    @Binding var document: GanttDocument
    let taskID: UUID?
    let selectedCount: Int
    let onError: (String) -> Void

    private var index: Int? { document.data.tasks.firstIndex { $0.id == taskID } }

    var body: some View {
        if let index {
            let task = document.data.tasks[index]
            Form {
                Section("Task") {
                    TextField("Title", text: $document.data.tasks[index].title)
                    FontFamilyPicker(title: "Font", selection: $document.data.tasks[index].fontName,
                                     defaultLabel: document.data.style.fontName.map { "File Font (\($0))" } ?? "File Font (System)")
                    DatePicker("Start", selection: startBinding(index), displayedComponents: .date)
                    DatePicker("End", selection: endBinding(index), displayedComponents: .date)
                    VStack(alignment: .leading) {
                        Text("Progress: \(Int(task.progress * 100))%")
                        Slider(value: $document.data.tasks[index].progress, in: 0...1, step: 0.05)
                    }
                    HStack {
                        ForEach(0..<PlannerPalette.colors.count, id: \.self) { i in
                            Button {
                                document.data.tasks[index].colorIndex = i
                            } label: {
                                Circle()
                                    .fill(PlannerPalette.color(i))
                                    .frame(width: 18, height: 18)
                                    .overlay {
                                        if i == task.colorIndex {
                                            Image(systemName: "checkmark").font(.caption2.bold()).foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(i + 1)")
                        }
                    }
                }
                Section("Notes") {
                    TextEditor(text: $document.data.tasks[index].notes)
                        .frame(minHeight: 90)
                }
                Section("Apple Reminders") {
                    Text("The reminder is due on the task's end date.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button(task.reminderID == nil ? "Add to Reminders" : "Update Reminder", systemImage: "bell.badge") {
                        push(task)
                    }
                    if task.reminderID != nil {
                        Button("Remove Reminder", systemImage: "bell.slash", role: .destructive) {
                            removeReminder(task)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            if selectedCount > 1 {
                ContentUnavailableView("\(selectedCount) Tasks Selected", systemImage: "chart.bar.xaxis",
                                       description: Text("Select a single task to edit its details."))
            } else {
                ContentUnavailableView("No Task Selected", systemImage: "chart.bar.xaxis")
            }
        }
    }

    private func startBinding(_ index: Int) -> Binding<Date> {
        Binding(
            get: { document.data.tasks[index].start },
            set: { newValue in
                let day = Calendar.current.startOfDay(for: newValue)
                document.data.tasks[index].start = day
                if document.data.tasks[index].end < day { document.data.tasks[index].end = day }
            }
        )
    }

    private func endBinding(_ index: Int) -> Binding<Date> {
        Binding(
            get: { document.data.tasks[index].end },
            set: { newValue in
                let day = Calendar.current.startOfDay(for: newValue)
                document.data.tasks[index].end = max(day, document.data.tasks[index].start)
            }
        )
    }

    private func push(_ task: GanttTask) {
        Task {
            do {
                let id = try await RemindersManager.shared.upsert(
                    identifier: task.reminderID,
                    title: task.title,
                    notes: task.notes,
                    start: task.start,
                    due: task.end,
                    includeTime: false,
                    completed: task.progress >= 1
                )
                if let i = document.data.tasks.firstIndex(where: { $0.id == task.id }) {
                    document.data.tasks[i].reminderID = id
                }
            } catch {
                onError(error.localizedDescription)
            }
        }
    }

    private func removeReminder(_ task: GanttTask) {
        guard let reminderID = task.reminderID else { return }
        Task {
            do {
                try await RemindersManager.shared.remove(identifier: reminderID)
                if let i = document.data.tasks.firstIndex(where: { $0.id == task.id }) {
                    document.data.tasks[i].reminderID = nil
                }
            } catch {
                onError(error.localizedDescription)
            }
        }
    }
}
