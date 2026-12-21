//
//  PlannerStyle.swift
//  EzPlanner
//
//  Appearance (system / light / dark) at app and file level, fonts, and small shared UI helpers.
//

import AppKit
import SwiftUI

enum AppSettings {
    static let appearanceKey = "appAppearance"
}

extension AppearanceChoice {
    /// `nil` means follow the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Applies the file's appearance override if present, otherwise the app-wide setting.
struct PlannerAppearance: ViewModifier {
    @AppStorage(AppSettings.appearanceKey) private var appChoice: AppearanceChoice = .system
    let fileOverride: AppearanceChoice?

    func body(content: Content) -> some View {
        content.preferredColorScheme((fileOverride ?? appChoice).colorScheme)
    }
}

extension View {
    func plannerAppearance(_ fileOverride: AppearanceChoice? = nil) -> some View {
        modifier(PlannerAppearance(fileOverride: fileOverride))
    }
}

// MARK: - Fonts

enum FontCatalog {
    static let families: [String] = NSFontManager.shared.availableFontFamilies
}

/// A font from a family name, or the system font when `name` is nil.
func plannerFont(_ name: String?, size: CGFloat, weight: Font.Weight = .regular) -> Font {
    guard let name else { return .system(size: size, weight: weight) }
    return Font.custom(name, size: size).weight(weight)
}

struct FontFamilyPicker: View {
    let title: LocalizedStringKey
    @Binding var selection: String?
    let defaultLabel: String

    var body: some View {
        Picker(title, selection: $selection) {
            Text(defaultLabel).tag(String?.none)
            Divider()
            ForEach(FontCatalog.families, id: \.self) { family in
                Text(family).font(.custom(family, size: 13)).tag(String?.some(family))
            }
        }
    }
}

/// Per-file appearance + font controls, shared by both editors.
struct FileStyleControls: View {
    @Binding var style: FileStyle

    var body: some View {
        Picker("Appearance", selection: $style.appearance) {
            Text("Use App Setting").tag(AppearanceChoice?.none)
            Divider()
            ForEach(AppearanceChoice.allCases) { choice in
                Text(choice.label).tag(AppearanceChoice?.some(choice))
            }
        }
        FontFamilyPicker(title: "Font", selection: $style.fontName, defaultLabel: "System")
    }
}

// MARK: - Settings window (app-wide)

struct SettingsView: View {
    @AppStorage(AppSettings.appearanceKey) private var appearance: AppearanceChoice = .system

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceChoice.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text("Applies to the whole app. Any file can override it from the Style button in its toolbar.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .padding()
        .plannerAppearance()
    }
}

// MARK: - Flow layout (wrapping chips)

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, width: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
