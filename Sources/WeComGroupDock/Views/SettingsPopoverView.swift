import SwiftUI
import WeComGroupDockCore

struct SettingsPopoverView: View {
    @ObservedObject var dock: DockCoordinator

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 12) {
                heading("外观风格", "paintpalette")
                segments("外观", AppearanceMode.allCases, \.appearance)
                tones
                segments("玻璃质感", GlassTranslucency.allCases, \.translucency)
            }.padding(12).glassCard(14)
            VStack(alignment: .leading, spacing: 10) {
                heading("同步规则", "folder")
                if dock.profiles.count > 1 {
                    Picker("企微账号", selection: Binding(get: { dock.profile }, set: { id in
                        dock.configure { $0.profile = id }
                    })) {
                        ForEach(dock.profiles, id: \.self) { Text($0).tag($0) }
                    }
                }
                Toggle("默认扫描子文件夹", isOn: binding(\.recursive))
                Picker("同名文件", selection: binding(\.policy)) {
                    ForEach(CopyConflictPolicy.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }.padding(12).glassCard(14)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    heading("自动化权限", "lock.shield")
                    Spacer()
                    Text(dock.permission.trusted ? "已授权" : "未授权")
                        .font(Glass.meta).foregroundStyle(dock.permission.trusted ? Color.green : .orange)
                        .padding(.horizontal, 8).frame(height: 21).glassCapsule()
                }
                Toggle("自动抓取与下载", isOn: binding(\.accessibility))
                Toggle("浮窗跟随企微当前群", isOn: binding(\.follow)).disabled(!dock.settings.accessibility)
                if !dock.permission.trusted {
                    Button("打开辅助功能授权") { dock.requestPermission() }.buttonStyle(GlassButton(primary: true))
                } else if !dock.permission.running {
                    Text("请启动企业微信").foregroundStyle(.secondary)
                }
            }.padding(12).glassCard(14)
        }.toggleStyle(.switch).controlSize(.small).padding(14).frame(width: 332)
            .background(GlassBackdrop()).glassStyle(dock.settings)
    }

    private func heading(_ text: String, _ icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(.tint)
            Text(text).font(.system(size: 13, weight: .semibold))
        }
    }

    private func segments<T: Hashable & RawRepresentable>(_ name: String, _ values: [T],
                                                          _ key: WritableKeyPath<AppSettings, T>) -> some View where T.RawValue == String {
        HStack(spacing: 4) {
            Text(name).font(Glass.control).frame(width: 54, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(values, id: \.self) { value in
                    let selected = dock.settings[keyPath: key] == value
                    Button { dock.style { $0[keyPath: key] = value } } label: {
                        Text(value.rawValue).font(Glass.control).frame(maxWidth: .infinity).frame(height: 24)
                            .foregroundStyle(selected ? .primary : .secondary)
                            .background { if selected { Color.clear.glassCapsule() } }
                            .contentShape(Glass.capsule)
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(2).background(Color.primary.opacity(0.075), in: Glass.capsule)
        }
    }

    private var tones: some View {
        HStack(spacing: 0) {
            Text("色调").font(Glass.control).frame(width: 58, alignment: .leading)
            ForEach(GlassThemePreset.allCases, id: \.self) { preset in
                let selected = dock.settings.themePreset == preset
                let color = GlassTheme.color(preset, custom: dock.settings.customAccentHex)
                Group {
                    if preset == .custom {
                        ColorPicker("自定义", selection: customColor, supportsOpacity: false)
                            .labelsHidden().controlSize(.mini).frame(width: 20, height: 20)
                            .overlay {
                                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center))
                                    .overlay(Circle().fill(color).padding(4)).allowsHitTesting(false)
                            }
                            .clipShape(Circle())
                            .simultaneousGesture(TapGesture().onEnded { dock.style { $0.themePreset = .custom } })
                    } else {
                        Button { dock.style { $0.themePreset = preset } } label: {
                            Circle().fill(color).frame(width: 19, height: 19)
                        }.buttonStyle(.plain)
                    }
                }.frame(width: 22, height: 22)
                    .overlay {
                        if selected {
                            Circle().strokeBorder(.white, lineWidth: 2).shadow(color: .black.opacity(0.2), radius: 1)
                                .allowsHitTesting(false)
                        }
                    }.frame(maxWidth: .infinity).help(preset.rawValue).accessibilityLabel(preset.rawValue)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var customColor: Binding<Color> {
        Binding(get: { Color(hex: dock.settings.customAccentHex) }, set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            dock.style {
                $0.customAccentHex = HexColor.format(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
                $0.themePreset = .custom
            }
        })
    }

    private func binding<T>(_ key: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { dock.settings[keyPath: key] }, set: { value in
            dock.configure { $0[keyPath: key] = value }
        })
    }
}
