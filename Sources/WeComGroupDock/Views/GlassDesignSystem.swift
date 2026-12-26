import SwiftUI
import WeComGroupDockCore

extension Color {
    init(hex: String) {
        let rgb = HexColor(hex)
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

struct GlassTheme: Equatable {
    let accent: Color
    let glassTint: Color
    let translucency: GlassTranslucency

    static func color(_ preset: GlassThemePreset, custom: String) -> Color {
        switch preset {
        case .system: Color(nsColor: .controlAccentColor)
        case .ocean: Color(hex: "#147DE4")
        case .graphite: Color(hex: "#738294")
        case .emerald: Color(hex: "#159674")
        case .amber: Color(hex: "#DB851C")
        case .violet: Color(hex: "#8963EC")
        case .rose: Color(hex: "#E65382")
        case .custom: Color(hex: custom)
        }
    }

    init(_ settings: AppSettings) {
        accent = Self.color(settings.themePreset, custom: settings.customAccentHex)
        glassTint = [.system, .graphite].contains(settings.themePreset) ? .clear : accent
        translucency = settings.translucency
    }
}

private enum ThemeKey: EnvironmentKey {
    static let defaultValue = GlassTheme(AppSettings())
}

private enum ChromeKey: EnvironmentKey {
    static let defaultValue = MacOSChromeProfile.detect()
}

extension EnvironmentValues {
    var chromeProfile: MacOSChromeProfile {
        get { self[ChromeKey.self] }
        set { self[ChromeKey.self] = newValue }
    }

    var glassTheme: GlassTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension View {
    func glassStyle(_ settings: AppSettings) -> some View {
        let theme = GlassTheme(settings)
        return environment(\.glassTheme, theme).tint(theme.accent)
    }
}

struct GlassBackdrop: View {
    @Environment(\.glassTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let opacity: Double = switch theme.translucency {
        case .clear: dark ? 0.06 : 0.10
        case .balanced: dark ? 0.13 : 0.20
        case .frosted: dark ? 0.24 : 0.34
        }
        VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
            .overlay((dark ? Color.black : Color.white).opacity(opacity))
            .overlay(theme.glassTint.opacity(dark ? 0.11 : 0.075))
            .overlay(LinearGradient(colors: [.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center))
            .allowsHitTesting(false)
    }
}

enum Glass {
    static let capsule = Capsule(style: .continuous)
    static func curve(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
    static let spring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    static let hover = Animation.easeOut(duration: 0.14)
    static let label = Font.system(size: 13, weight: .medium)
    static let meta = Font.system(size: 11)
    static let control = Font.system(size: 12, weight: .medium)
}

private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let floating: Bool
    var rimOnly = false
    @Environment(\.colorScheme) var scheme

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        let tint = dark ? (floating ? 0.085 : 0.055) : (floating ? 0.56 : 0.42)
        let specular = LinearGradient(colors: [.white.opacity(dark ? 0.28 : 0.85),
                                               .white.opacity(dark ? 0.05 : 0.18)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
        content.background {
            if !rimOnly {
                shape.fill(floating ? Material.thin : Material.ultraThin)
                    .overlay(shape.fill(.white.opacity(tint)))
                    .overlay {
                        if floating {
                            shape.fill(LinearGradient(colors: [.white.opacity(dark ? 0.095 : 0.08), .clear],
                                                      startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .shadow(color: .black.opacity(floating ? (dark ? 0.34 : 0.10) : 0), radius: 16, y: 6)
            }
        }
        .overlay {
            ZStack {
                shape.strokeBorder(.black.opacity(dark ? 0.34 : 0.07), lineWidth: 0.5)
                shape.inset(by: 0.5).strokeBorder(specular, lineWidth: 0.85)
            }.clipShape(shape).allowsHitTesting(false)
        }
    }
}

private struct GlassCard: ViewModifier {
    @Environment(\.chromeProfile) private var chrome
    let radius: CGFloat?
    let floating: Bool
    func body(content: Content) -> some View {
        content.modifier(GlassSurface(shape: Glass.curve(radius ?? chrome.cardCornerRadius), floating: floating))
    }
}

extension View {
    func glassCard(_ radius: CGFloat? = nil, floating: Bool = false) -> some View {
        modifier(GlassCard(radius: radius, floating: floating))
    }

    func glassCapsule(floating: Bool = false) -> some View {
        modifier(GlassSurface(shape: Glass.capsule, floating: floating))
    }

    func rim<S: InsettableShape>(_ shape: S) -> some View {
        modifier(GlassSurface(shape: shape, floating: false, rimOnly: true))
    }

    func interactiveHover() -> some View { modifier(HoverHighlight()) }
}

private struct HoverHighlight: ViewModifier {
    @Environment(\.colorScheme) var scheme
    @State private var hovered = false
    func body(content: Content) -> some View {
        content.background(Color.primary.opacity(hovered ? (scheme == .dark ? 0.10 : 0.06) : 0),
                           in: Glass.capsule)
            .onHover { hovered = $0 }.animation(Glass.hover, value: hovered)
    }
}

struct GlassButton: ButtonStyle {
    @Environment(\.glassTheme) private var theme
    var primary = false
    var icon = false
    var size: CGFloat = 27
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Glass.control).lineLimit(1).fixedSize()
            .foregroundStyle(primary ? Color.white : Color.primary)
            .padding(.horizontal, icon ? 0 : 11)
            .frame(width: icon ? size : nil, height: size)
            .interactiveHover()
            .background {
                if primary {
                    Glass.capsule.fill(theme.accent)
                        .overlay(Glass.capsule.fill(LinearGradient(colors: [.white.opacity(0.24), .clear],
                                                                  startPoint: .top, endPoint: .bottom)))
                        .overlay(Glass.capsule.strokeBorder(.white.opacity(0.32), lineWidth: 0.85))
                        .shadow(color: theme.accent.opacity(0.28), radius: 5, y: 2)
                } else {
                    Color.clear.glassCapsule()
                }
            }
            .contentShape(Glass.capsule)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .animation(reduce ? nil : Glass.spring, value: configuration.isPressed)
    }
}

struct IconButton: View {
    let title: String
    let icon: String
    let size: CGFloat
    let action: () -> Void
    init(_ title: String, _ icon: String, size: CGFloat = 28, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.size = size
        self.action = action
    }
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: size * 0.46, weight: .medium)) }
            .buttonStyle(GlassButton(icon: true, size: size)).help(title).accessibilityLabel(title)
    }
}

extension FileCategory {
    var tint: Color {
        switch self {
        case .ppt: .orange
        case .word: .blue
        case .pdf: .red
        case .excel: .green
        case .image: .purple
        case .archive: Color(nsColor: .systemGray)
        case .media: .pink
        case .text: .teal
        case .other: .gray
        }
    }
}

struct NotificationView: View {
    @Environment(\.glassTheme) private var theme
    @ObservedObject var dock: DockCoordinator
    var body: some View {
        if let message = dock.issue ?? dock.toast {
            HStack(spacing: 8) {
                Image(systemName: dock.issue != nil ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(dock.issue != nil ? Color.orange : theme.accent)
                Text(message).font(.callout).lineLimit(3).help(message)
                Spacer(minLength: 0)
                if dock.issue != nil {
                    Button("重试") { dock.refresh() }.buttonStyle(GlassButton(size: 23)).disabled(dock.busy)
                }
            }.padding(10).glassCard(floating: true)
        }
    }
}
