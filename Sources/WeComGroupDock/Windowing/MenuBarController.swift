import AppKit
import Combine
import WeComGroupDockCore

@MainActor
final class MenuBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var subscription: AnyCancellable?
    private let dock: DockCoordinator

    init(dock: DockCoordinator) {
        self.dock = dock
        super.init()
        item.button?.image = NSImage(systemSymbolName: "tray.and.arrow.down.fill", accessibilityDescription: "企微群文件")
        item.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        for (title, selector) in [("显示/隐藏浮窗", #selector(toggle)), ("打开紧凑主窗口", #selector(openMain)),
                                  ("立即重新扫描", #selector(scan)), ("权限与设置", #selector(settings)),
                                  ("退出 WeComGroupDock", #selector(quit))] {
            if selector == #selector(quit) { menu.addItem(.separator()) }
            menu.addItem(withTitle: title, action: selector, keyEquivalent: "").target = self
        }
        item.menu = menu
        subscription = dock.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            guard let self else { return }
            let count = self.dock.total
            self.item.button?.title = count > 0 ? " \(count)" : ""
        }
    }

    @objc private func toggle() { WindowCoordinator.shared.toggleHUD() }
    @objc private func openMain() { WindowCoordinator.shared.showMain() }
    @objc private func scan() { dock.refresh() }
    @objc private func settings() { WindowCoordinator.shared.showMain(settings: true) }
    @objc private func quit() { NSApp.terminate(nil) }
}
