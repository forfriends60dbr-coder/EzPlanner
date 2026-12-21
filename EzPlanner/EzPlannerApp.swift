//
//  EzPlannerApp.swift
//  EzPlanner
//
//  Created by Admin on 21/12/26.
//

import SwiftUI

@main
struct EzPlannerApp: App {
    var body: some Scene {
        // Startup window with "New Mind Map" / "New Gantt Chart" buttons. Declared first so it opens at launch.
        Window("Welcome to EzPlanner", id: LauncherView.windowID) {
            LauncherView()
        }
        .windowResizability(.contentSize)
        .commands { NewDocumentCommands() }

        // Two document types: Mind Map (.ezmind) and Gantt Chart (.ezgantt).
        DocumentGroup(newDocument: MindMapDocument()) { file in
            MindMapEditorView(document: file.$document)
        }
        DocumentGroup(newDocument: GanttDocument()) { file in
            GanttEditorView(document: file.$document)
        }

        // App-wide preferences (⌘,).
        Settings {
            SettingsView()
        }
    }
}

/// Replaces File ▸ New: ⌘N shows the startup window again, and both project types are listed below it.
struct NewDocumentCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.newDocument) private var newDocument

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New…") {
                openWindow(id: LauncherView.windowID)
            }
            .keyboardShortcut("n", modifiers: .command)

            Divider()

            Button("New Mind Map") {
                newDocument(MindMapDocument())
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("New Gantt Chart") {
                newDocument(GanttDocument())
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])
        }
    }
}
