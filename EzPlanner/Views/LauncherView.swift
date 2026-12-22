//
//  LauncherView.swift
//  EzPlanner
//
//  Startup window: pick which kind of project to create, or open an existing one.
//

import AppKit
import EzPlannerKit
import SwiftUI

struct LauncherView: View {
    static let windowID = "launcher"

    @Environment(\.newDocument) private var newDocument
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("EzPlanner")
                    .font(.largeTitle.bold())
                Text("What would you like to create?")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                choiceButton(title: "New Mind Map",
                             subtitle: "Brainstorm as a map or an outline",
                             symbol: "point.3.connected.trianglepath.dotted",
                             color: PlannerPalette.color(0)) {
                    newDocument(MindMapDocument())
                    dismissWindow(id: Self.windowID)
                }
                choiceButton(title: "New Gantt Chart",
                             subtitle: "Schedule tasks on a timeline",
                             symbol: "chart.bar.xaxis",
                             color: PlannerPalette.color(3)) {
                    newDocument(GanttDocument())
                    dismissWindow(id: Self.windowID)
                }
            }

            Button("Open Existing…") {
                NSDocumentController.shared.openDocument(nil)
                dismissWindow(id: Self.windowID)
            }
            .buttonStyle(.link)
        }
        .padding(32)
        .frame(minWidth: 480)
        .plannerAppearance()
    }

    private func choiceButton(title: String, subtitle: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 36))
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 190, height: 140)
            .background(
                RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                    .fill(color.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius)
                    .strokeBorder(color.opacity(0.5), lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: PlannerMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
    }
}
