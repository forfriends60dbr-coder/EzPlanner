//
//  PlannerDocuments.swift
//  EzPlanner
//
//  The two custom file formats: .ezmind (mind map) and .ezgantt (Gantt chart).
//  Both are pretty-printed JSON with a version field.
//

import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// `.ezmind` — declared in Info.plist (UTExportedTypeDeclarations).
    nonisolated static let ezMindMap = UTType(exportedAs: "Home-From-Work.EzPlanner.mindmap")
    /// `.ezgantt` — declared in Info.plist (UTExportedTypeDeclarations).
    nonisolated static let ezGantt = UTType(exportedAs: "Home-From-Work.EzPlanner.gantt")
}

private nonisolated func makeEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
}

private nonisolated func makeDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
}

struct MindMapDocument: FileDocument {
    nonisolated static var readableContentTypes: [UTType] { [.ezMindMap] }
    nonisolated static var writableContentTypes: [UTType] { [.ezMindMap] }

    var data: MindMapData

    init() {
        data = MindMapData()
    }

    nonisolated init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = try makeDecoder().decode(MindMapData.self, from: bytes)
    }

    nonisolated func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try makeEncoder().encode(data))
    }
}

struct GanttDocument: FileDocument {
    nonisolated static var readableContentTypes: [UTType] { [.ezGantt] }
    nonisolated static var writableContentTypes: [UTType] { [.ezGantt] }

    var data: GanttData

    init() {
        data = GanttData()
    }

    nonisolated init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = try makeDecoder().decode(GanttData.self, from: bytes)
    }

    nonisolated func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try makeEncoder().encode(data))
    }
}
