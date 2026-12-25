import Combine
import SwiftUI
import WeComGroupDockCore

@MainActor
final class WindowCoordinator: ObservableObject {
    static let shared = WindowCoordinator()
    let dock = DockCoordinator()
    @Published var settingsOpen = false
    private lazy var main = CompactMainWindowController(dock: dock)
    lazy var hud = FloatingHUDPanelController(dock: dock)
    private lazy var menu = MenuBarController(dock: dock)

    private var presentation = WindowPresentationState.hidden
    private var appearanceChanges: AnyCancellable?

    func start() {
        appearanceChanges = dock.objectWillChange.receive(on: DispatchQueue.main)
            .map { [weak self] in self?.dock.settings.appearance ?? .system }
            .removeDuplicates()
            .sink { [weak self] mode in
                let appearance: NSAppearance? = mode == .system ? nil :
                    NSAppearance(named: mode == .dark ? .darkAqua : .aqua)
                NSApp.appearance = appearance
                self?.main.window?.appearance = appearance
                self?.hud.window?.appearance = appearance
            }
        _ = menu
        showMain()
        dock.start()
    }

    func showMain(settings: Bool = false) {
        present(.openMain, settings: settings)
    }

    func mainClosed() { present(.closeMain) }
    func switchToHUD() { present(.openHUD) }
    func toggleHUD() { present(.toggleHUD) }

    private func present(_ action: WindowPresentationState.Action, settings: Bool = false) {
        presentation.apply(action)
        switch presentation {
        case .main:
            hud.window?.orderOut(nil)
            dock.hudVisible = false
            NSApp.setActivationPolicy(.regular)
            main.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            settingsOpen = settings
        case .hud:
            settingsOpen = false
            main.window?.orderOut(nil)
            NSApp.setActivationPolicy(.accessory)
            dock.hudVisible = true
            hud.window?.orderFrontRegardless()
        case .hidden:
            settingsOpen = false
            hud.window?.orderOut(nil)
            dock.hudVisible = false
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
