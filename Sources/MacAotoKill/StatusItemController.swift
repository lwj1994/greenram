import AppKit
import SwiftUI

/// 菜单栏叶子图标，点击在图标下方弹出 SwiftUI 面板。
@MainActor
final class StatusItemController: NSObject, NSWindowDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel: StatusPanel
    private let onWillShow: () -> Void
    private let onVisibilityChange: () -> Void
    private var isExceeded: Bool?
    private var outsideClickMonitor: Any?

    var isPanelShown: Bool {
        panel.isVisible
    }

    init<Content: View>(
        content: Content,
        onWillShow: @escaping () -> Void,
        onVisibilityChange: @escaping () -> Void
    ) {
        self.onWillShow = onWillShow
        self.onVisibilityChange = onVisibilityChange
        let hostingController = NSHostingController(rootView: content)
        hostingController.sizingOptions = .preferredContentSize
        panel = StatusPanel(contentViewController: hostingController)
        super.init()

        panel.delegate = self
        panel.onCancel = { [weak self] in self?.closePanel() }

        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel(_:))
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    func update(isExceeded: Bool, toolTip: String) {
        if self.isExceeded != isExceeded {
            self.isExceeded = isExceeded
            statusItem.button?.image = LeafGlyph.statusImage(isExceeded: isExceeded)
        }
        updateToolTip(toolTip)
    }

    /// 系统偶尔漏发鼠标离开事件，提示会留在屏幕上；此时直接重设文案，提示会跳到鼠标旁重新弹出。
    /// 先清空再设置可以收起残留的提示。鼠标停在图标上且文案没变时不动，避免打断正常查看。
    private func updateToolTip(_ toolTip: String) {
        guard let button = statusItem.button else { return }
        let isHovering = button.window?.frame.contains(NSEvent.mouseLocation) ?? false
        if isHovering, button.toolTip == toolTip { return }
        button.toolTip = nil
        button.toolTip = toolTip
    }

    func closePanel() {
        guard panel.isVisible else { return }
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        panel.orderOut(nil)
        onVisibilityChange()
    }

    @objc private func togglePanel(_ sender: Any?) {
        if panel.isVisible {
            closePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        onWillShow()
        pinPanelBelowStatusItem()
        panel.makeKeyAndOrderFront(nil)
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.closeUnlessClickingStatusItem()
        }
        onVisibilityChange()
    }

    /// 点叶子图标本身由 togglePanel 处理。按下时就关掉的话，松开又会重新打开。
    private func closeUnlessClickingStatusItem() {
        let isClickingStatusItem = NSEvent.pressedMouseButtons != 0
            && (statusItemFrame?.contains(NSEvent.mouseLocation) ?? false)
        if !isClickingStatusItem {
            closePanel()
        }
    }

    private var statusItemFrame: NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    /// 面板水平居中对齐图标，不超出屏幕左右边缘。
    private func pinPanelBelowStatusItem() {
        guard let itemFrame = statusItemFrame, let screen = statusItem.button?.window?.screen ?? NSScreen.main else { return }
        let margin: CGFloat = 8
        let maxX = screen.visibleFrame.maxX - margin - panel.frame.width
        let x = max(min(itemFrame.midX - panel.frame.width / 2, maxX), screen.visibleFrame.minX + margin)
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: itemFrame.minY - 4))
    }

    func windowDidResignKey(_ notification: Notification) {
        closeUnlessClickingStatusItem()
    }

    /// 内容高度变化时保持顶边贴着菜单栏。
    func windowDidResize(_ notification: Notification) {
        guard panel.isVisible else { return }
        pinPanelBelowStatusItem()
    }
}

/// 无边框浮窗，圆角和底色由内容自己画。
/// 能接收点击和按键，但不激活 GreenRAM，所以打开面板不会把用户正在用的 App 挤到后台。
private final class StatusPanel: NSPanel {
    var onCancel: () -> Void = {}

    init(contentViewController: NSViewController) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.contentViewController = contentViewController
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        hidesOnDeactivate = false
        allowsToolTipsWhenApplicationIsInactive = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool {
        true
    }

    /// Esc。
    override func cancelOperation(_ sender: Any?) {
        onCancel()
    }
}
