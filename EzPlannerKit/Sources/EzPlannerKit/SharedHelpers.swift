//
//  SharedHelpers.swift
//  EzPlannerKit
//
//  Small helpers used by both the app and the Quick Look extension.
//

import AppKit
import SwiftUI

extension Color {
    /// Parses "#RRGGBB" (the "#" is optional).
    public init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    /// "#RRGGBB" in sRGB.
    public var hexString: String {
        let color = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return String(format: "#%02X%02X%02X",
                      Int((color.redComponent * 255).rounded()),
                      Int((color.greenComponent * 255).rounded()),
                      Int((color.blueComponent * 255).rounded()))
    }
}

/// A font from a family name, or the system font when `name` is nil.
public func plannerFont(_ name: String?, size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
    let base: Font = name.map { Font.custom($0, size: size) } ?? .system(size: size)
    let weighted = base.weight(weight)
    return italic ? weighted.italic() : weighted
}

/// Settings shared by the file reader and writer (ISO-8601 dates).
public enum PlannerCoding {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
