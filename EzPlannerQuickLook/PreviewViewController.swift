//
//  PreviewViewController.swift
//  EzPlannerQuickLook
//
//  Quick Look preview for .ezmind and .ezgantt files: draws the mind map / Gantt chart
//  instead of the raw JSON.
//

import Cocoa
import EzPlannerKit
import Quartz
import SwiftUI

class PreviewViewController: NSViewController, QLPreviewingController {

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 620))
        preferredContentSize = NSSize(width: 900, height: 620)
    }

    func preparePreviewOfFile(at url: URL) async throws {
        let data = try Data(contentsOf: url)
        let decoder = PlannerCoding.makeDecoder()

        // Choose the renderer from the file extension (types are declared by the host app).
        let content: AnyView
        switch url.pathExtension.lowercased() {
        case "ezgantt":
            content = AnyView(GanttPreviewView(data: try decoder.decode(GanttData.self, from: data)))
        default:
            content = AnyView(MindMapPreviewView(data: try decoder.decode(MindMapData.self, from: data)))
        }

        await MainActor.run {
            let hosting = NSHostingView(rootView: content)
            hosting.frame = view.bounds
            hosting.autoresizingMask = [.width, .height]
            view.subviews.forEach { $0.removeFromSuperview() }
            view.addSubview(hosting)
        }
    }
}
