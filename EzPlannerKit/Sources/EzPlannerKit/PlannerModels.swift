//
//  PlannerModels.swift
//  EzPlanner
//
//  Codable value types stored inside .ezmind and .ezgantt files.
//  Decoding is tolerant: fields added in later versions fall back to defaults,
//  so files written by older builds still open.
//

import Foundation

// MARK: - Shared style

public enum AppearanceChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// Per-file look. `nil` values mean "use the default / app setting".
public struct FileStyle: Codable, Hashable, Sendable {
    public var fontName: String?
    public var appearance: AppearanceChoice?

    public init(fontName: String? = nil, appearance: AppearanceChoice? = nil) {
        self.fontName = fontName
        self.appearance = appearance
    }
}

// MARK: - Mind map

public enum MindMapLayoutStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case rightward, balanced, downward, radial
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .rightward: "Right Tree"
        case .balanced: "Both Sides"
        case .downward: "Top-Down Tree"
        case .radial: "Radial"
        }
    }
    public var symbol: String {
        switch self {
        case .rightward: "arrow.right"
        case .balanced: "arrow.left.arrow.right"
        case .downward: "arrow.down"
        case .radial: "circle.dotted"
        }
    }
}

public enum NodeShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case rounded, rectangle, capsule, ellipse
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .rounded: "Rounded"
        case .rectangle: "Rectangle"
        case .capsule: "Capsule"
        case .ellipse: "Ellipse"
        }
    }
    public var symbol: String {
        switch self {
        case .rounded: "rectangle.roundedtop"
        case .rectangle: "rectangle"
        case .capsule: "capsule"
        case .ellipse: "oval"
        }
    }
}

public struct MindNode: Codable, Identifiable, Hashable, Sendable {
    /// Size of a node at scale 1.
    public static let baseSize = CGSize(width: 170, height: 46)
    public static let scaleRange: ClosedRange<Double> = 0.6...2.0

    public var id: UUID
    public var title: String
    public var notes: String
    public var isDone: Bool
    public var isCollapsed: Bool
    public var dueDate: Date?
    /// Identifier of the linked Apple Reminders item, if any.
    public var reminderID: String?
    /// Lowercased tags without the leading "#".
    public var tags: [String]
    /// Overrides the file font for this node.
    public var fontName: String?
    /// Point size override; `nil` uses the default, which grows with `sizeScale`.
    public var fontSize: Double?
    public var isBold: Bool
    public var isItalic: Bool
    public var isUnderlined: Bool
    public var shape: NodeShape
    /// Multiplier on the base node size.
    public var sizeScale: Double
    /// Custom node color as "#RRGGBB"; `nil` uses the automatic color for the node's generation.
    public var colorHex: String?
    public var children: [MindNode]

    /// On-canvas size of this node.
    public var size: CGSize {
        CGSize(width: Self.baseSize.width * sizeScale, height: Self.baseSize.height * sizeScale)
    }

    public init(
        id: UUID = UUID(),
        title: String = "New Idea",
        notes: String = "",
        isDone: Bool = false,
        isCollapsed: Bool = false,
        dueDate: Date? = nil,
        reminderID: String? = nil,
        tags: [String] = [],
        fontName: String? = nil,
        fontSize: Double? = nil,
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderlined: Bool = false,
        shape: NodeShape = .rounded,
        sizeScale: Double = 1,
        colorHex: String? = nil,
        children: [MindNode] = []
    ) {
        self.colorHex = colorHex
        self.fontSize = fontSize
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderlined = isUnderlined
        self.shape = shape
        self.sizeScale = sizeScale
        self.id = id
        self.title = title
        self.notes = notes
        self.isDone = isDone
        self.isCollapsed = isCollapsed
        self.dueDate = dueDate
        self.reminderID = reminderID
        self.tags = tags
        self.fontName = fontName
        self.children = children
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "New Idea"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isDone = try c.decodeIfPresent(Bool.self, forKey: .isDone) ?? false
        isCollapsed = try c.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        reminderID = try c.decodeIfPresent(String.self, forKey: .reminderID)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName)
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize)
        isBold = try c.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        isItalic = try c.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        isUnderlined = try c.decodeIfPresent(Bool.self, forKey: .isUnderlined) ?? false
        shape = try c.decodeIfPresent(NodeShape.self, forKey: .shape) ?? .rounded
        let scale = try c.decodeIfPresent(Double.self, forKey: .sizeScale) ?? 1
        sizeScale = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
        children = try c.decodeIfPresent([MindNode].self, forKey: .children) ?? []
    }

    /// Search match on title, notes or tags. A leading "#" matches tags only (by prefix).
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        if q.hasPrefix("#") {
            let tag = String(q.dropFirst())
            return tag.isEmpty ? !tags.isEmpty : tags.contains { $0.hasPrefix(tag) }
        }
        return title.lowercased().contains(q)
            || notes.lowercased().contains(q)
            || tags.contains { $0.contains(q) }
    }
}

public struct MindMapData: Codable, Hashable, Sendable {
    public var version = 2
    public var root = MindNode(title: "Central Topic")
    public var layout: MindMapLayoutStyle = .rightward
    public var style = FileStyle()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        root = try c.decodeIfPresent(MindNode.self, forKey: .root) ?? MindNode(title: "Central Topic")
        layout = try c.decodeIfPresent(MindMapLayoutStyle.self, forKey: .layout) ?? .rightward
        style = try c.decodeIfPresent(FileStyle.self, forKey: .style) ?? FileStyle()
    }

    // MARK: Tree helpers

    public func node(withID id: UUID) -> MindNode? {
        Self.find(id, in: root)
    }

    private static func find(_ id: UUID, in node: MindNode) -> MindNode? {
        if node.id == id { return node }
        for child in node.children {
            if let hit = find(id, in: child) { return hit }
        }
        return nil
    }

    /// The parent of `id`, or nil for the root / unknown ids.
    public func parent(of id: UUID) -> MindNode? {
        func walk(_ node: MindNode) -> MindNode? {
            if node.children.contains(where: { $0.id == id }) { return node }
            for child in node.children {
                if let hit = walk(child) { return hit }
            }
            return nil
        }
        return walk(root)
    }

    /// Ids from the root down to `id` (inclusive); empty if not found.
    public func path(to id: UUID) -> [UUID] {
        var result: [UUID] = []
        func walk(_ node: MindNode) -> Bool {
            result.append(node.id)
            if node.id == id { return true }
            for child in node.children where walk(child) { return true }
            result.removeLast()
            return false
        }
        return walk(root) ? result : []
    }

    /// Applies `body` to the node with the given id. Returns true if found.
    @discardableResult
    public mutating func update(_ id: UUID, _ body: (inout MindNode) -> Void) -> Bool {
        Self.update(id, in: &root, body)
    }

    private static func update(_ id: UUID, in node: inout MindNode, _ body: (inout MindNode) -> Void) -> Bool {
        if node.id == id {
            body(&node)
            return true
        }
        for index in node.children.indices {
            if update(id, in: &node.children[index], body) { return true }
        }
        return false
    }

    /// Adds a child to `parentID` and returns the new node's id.
    @discardableResult
    public mutating func addChild(to parentID: UUID, title: String = "New Idea") -> UUID? {
        let child = MindNode(title: title)
        let found = update(parentID) {
            $0.isCollapsed = false
            $0.children.append(child)
        }
        return found ? child.id : nil
    }

    /// Adds a sibling right after `id`. Falls back to a child when `id` is the root.
    @discardableResult
    public mutating func addSibling(after id: UUID, title: String = "New Idea") -> UUID? {
        if id == root.id { return addChild(to: id, title: title) }
        let sibling = MindNode(title: title)
        return Self.insertSibling(sibling, after: id, in: &root) ? sibling.id : nil
    }

    private static func insertSibling(_ sibling: MindNode, after id: UUID, in node: inout MindNode) -> Bool {
        if let index = node.children.firstIndex(where: { $0.id == id }) {
            node.children.insert(sibling, at: index + 1)
            return true
        }
        for index in node.children.indices {
            if insertSibling(sibling, after: id, in: &node.children[index]) { return true }
        }
        return false
    }

    /// Removes a node (never the root). Returns the id of the parent for selection.
    @discardableResult
    public mutating func remove(_ id: UUID) -> UUID? {
        guard id != root.id else { return nil }
        return Self.remove(id, from: &root)
    }

    private static func remove(_ id: UUID, from node: inout MindNode) -> UUID? {
        if let index = node.children.firstIndex(where: { $0.id == id }) {
            node.children.remove(at: index)
            return node.id
        }
        for index in node.children.indices {
            if let parent = remove(id, from: &node.children[index]) { return parent }
        }
        return nil
    }

    /// Removes several nodes at once (the root is ignored, and nodes already removed with an
    /// ancestor are skipped). Returns the surviving parents, handy for choosing a new selection.
    @discardableResult
    public mutating func remove(all ids: Set<UUID>) -> Set<UUID> {
        var parents: Set<UUID> = []
        for id in ids where id != root.id {
            if node(withID: id) != nil, let parent = remove(id) { parents.insert(parent) }
        }
        return parents.filter { node(withID: $0) != nil }
    }

    /// Every node in depth-first order with its depth. Collapsed subtrees are skipped when `respectCollapse` is true.
    public func flattened(respectCollapse: Bool) -> [(node: MindNode, depth: Int)] {
        var result: [(MindNode, Int)] = []
        func walk(_ node: MindNode, _ depth: Int) {
            result.append((node, depth))
            if respectCollapse && node.isCollapsed { return }
            for child in node.children { walk(child, depth + 1) }
        }
        walk(root, 0)
        return result
    }

    public var allNodes: [MindNode] { flattened(respectCollapse: false).map(\.node) }

    /// Every tag used in the file with how many nodes carry it, most used first.
    public var tagCounts: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for node in allNodes {
            for tag in node.tags { counts[tag, default: 0] += 1 }
        }
        return counts.map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }
}

// MARK: - Gantt

public struct GanttTask: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    /// Start of day.
    public var start: Date
    /// Inclusive end of day.
    public var end: Date
    /// 0...1
    public var progress: Double
    public var colorIndex: Int
    public var reminderID: String?
    /// Overrides the file font for this task's label.
    public var fontName: String?

    public init(
        id: UUID = UUID(),
        title: String = "New Task",
        notes: String = "",
        start: Date,
        end: Date,
        progress: Double = 0,
        colorIndex: Int = 0,
        reminderID: String? = nil,
        fontName: String? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.start = start
        self.end = end
        self.progress = progress
        self.colorIndex = colorIndex
        self.reminderID = reminderID
        self.fontName = fontName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let today = Calendar.current.startOfDay(for: .now)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "New Task"
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        start = try c.decodeIfPresent(Date.self, forKey: .start) ?? today
        end = try c.decodeIfPresent(Date.self, forKey: .end) ?? start
        progress = try c.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        reminderID = try c.decodeIfPresent(String.self, forKey: .reminderID)
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName)
    }
}

public struct GanttData: Codable, Hashable, Sendable {
    public var version = 2
    public var tasks: [GanttTask]
    public var style = FileStyle()

    public init() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        tasks = [
            GanttTask(title: "Plan", start: day(0), end: day(2), progress: 0.5, colorIndex: 0),
            GanttTask(title: "Build", start: day(3), end: day(9), progress: 0, colorIndex: 1)
        ]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        tasks = try c.decodeIfPresent([GanttTask].self, forKey: .tasks) ?? []
        style = try c.decodeIfPresent(FileStyle.self, forKey: .style) ?? FileStyle()
    }
}
