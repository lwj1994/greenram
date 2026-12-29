import AppKit
import SwiftUI

/// 菜单栏叶子图标，点击弹出 SwiftUI 面板。
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private let onWillShow: () -> Void
    private let onVisibilityChange: () -> Void
    private var isExceeded: Bool?

    var isPopoverShown: Bool {
        popover.isShown
    }

    init<Content: View>(
        content: Content,
        onWillShow: @escaping () -> Void,
        onVisibilityChange: @escaping () -> Void
    ) {
        self.onWillShow = onWillShow
        self.onVisibilityChange = onVisibilityChange
        super.init()

        let hostingController = NSHostingController(rootView: content)
        hostingController.sizingOptions = .preferredContentSize
        popover.contentViewController = hostingController
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover(_:))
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

    func closePopover() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
            return
        }
        guard let button = statusItem.button else { return }
        onWillShow()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidShow(_ notification: Notification) {
        onVisibilityChange()
    }

    func popoverDidClose(_ notification: Notification) {
        onVisibilityChange()
    }
}
