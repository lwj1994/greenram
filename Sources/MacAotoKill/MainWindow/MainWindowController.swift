import AppKit
import AppleViewModel
import MacAotoKillCore
import SwiftUI

@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate {
    private static let frameAutosaveName = "GreenRAMMainWindow"
    private let onVisibilityChange: () -> Void

    var isOpen: Bool {
        window?.isVisible ?? false
    }

    var isVisibleOnScreen: Bool {
        guard let window else { return false }
        return window.isVisible && window.occlusionState.contains(.visible)
    }

    init(
        dashboardSpec: ViewModelSpec<DashboardViewModel>,
        settingsSpec: ViewModelSpec<SettingsViewModel>,
        onVisibilityChange: @escaping () -> Void
    ) {
        self.onVisibilityChange = onVisibilityChange

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        // 空工具栏只为拿到 52pt 的 unified 标题栏，红绿灯才会在页面标题条里垂直居中。
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = AppIdentity.name
        window.backgroundColor = .appWindow
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        super.init(window: window)

        let hostingController = NSHostingController(
            rootView: MainView(dashboardSpec: dashboardSpec, settingsSpec: settingsSpec)
        )
        hostingController.sizingOptions = []
        window.contentViewController = hostingController
        window.contentMinSize = NSSize(width: 920, height: 620)
        window.setContentSize(NSSize(width: 1120, height: 760))
        window.delegate = self
        if !window.setFrameUsingName(Self.frameAutosaveName) {
            window.center()
        }
        window.setFrameAutosaveName(Self.frameAutosaveName)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(occlusionStateDidChange(_:)),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: window
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        // 窗口上屏时系统会选中页面上的第一个输入框。直接打开到设置页时，误按键就改了阈值。
        window?.makeFirstResponder(nil)
        NSApp.activate(ignoringOtherApps: true)
        onVisibilityChange()
    }

    /// 全屏时工具栏默认固定在屏幕顶部，会盖住页面标题条；让它跟菜单栏一起自动隐藏。
    /// `.autoHideToolbar` 必须和 `.fullScreen`、`.autoHideMenuBar` 一起给，否则系统会抛异常。
    func window(
        _ window: NSWindow,
        willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions
    ) -> NSApplication.PresentationOptions {
        [.fullScreen, .autoHideMenuBar, .autoHideDock, .autoHideToolbar]
    }

    func windowWillClose(_ notification: Notification) {
        // 关闭动画结束后 isVisible 才变为 false。
        DispatchQueue.main.async { [weak self] in
            self?.onVisibilityChange()
        }
    }

    @objc private func occlusionStateDidChange(_ notification: Notification) {
        onVisibilityChange()
    }
}
