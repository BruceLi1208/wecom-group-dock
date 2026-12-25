import Foundation

public enum WindowPresentationState {
    case hidden, main, hud
    public enum Action { case openMain, openHUD, toggleHUD, closeMain }

    public mutating func apply(_ action: Action) {
        switch action {
        case .openMain: self = .main
        case .openHUD: self = .hud
        case .toggleHUD: self = self == .hud ? .hidden : .hud
        case .closeMain: if self == .main { self = .hidden }
        }
    }
}

public enum AppearanceMode: String, CaseIterable, Codable, Hashable {
    case system = "跟随系统", light = "浅色", dark = "深色"
}

public enum GlassThemePreset: String, CaseIterable, Codable, Hashable {
    case system = "系统", ocean = "冰川蓝", graphite = "星际灰", emerald = "森屿绿"
    case amber = "暖琥珀", violet = "星云紫", rose = "樱霞粉", custom = "自定义"
}

public enum GlassTranslucency: String, CaseIterable, Codable, Hashable {
    case clear = "通透", balanced = "标准", frosted = "柔雾"
}

public struct HexColor: Equatable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(_ hex: String) {
        let raw = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = raw.utf8.count == 6 && raw.utf8.allSatisfy(\.isHex) ? Int(raw, radix: 16) : nil
        let rgb = value ?? 0x0A84FF
        red = Double(rgb >> 16) / 255
        green = Double((rgb >> 8) & 255) / 255
        blue = Double(rgb & 255) / 255
    }

    public static func format(red: Double, green: Double, blue: Double) -> String {
        func byte(_ value: Double) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    public var hex: String { Self.format(red: red, green: green, blue: blue) }
}

extension AppSettings {
    public static func clampedWidth(_ width: Double, total: Double = .infinity) -> Double {
        min(max(208, width.isFinite ? width : 268), 440, max(208, total - 440))
    }

    mutating func copyStyle(from other: AppSettings) {
        appearance = other.appearance
        themePreset = other.themePreset
        customAccentHex = other.customAccentHex
        translucency = other.translucency
        sidebarWidth = Self.clampedWidth(other.sidebarWidth)
    }
}
