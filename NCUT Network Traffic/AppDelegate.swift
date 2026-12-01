import Foundation
import Combine
import AppKit
import SwiftUI

// ponytail: MenuBarExtra 的标题在部分系统上只显示图标不跟文字，
// 改用 NSStatusItem 直接写 button.title + button.image，所见即所得。
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, ObservableObject {
    /// 唯一的自举入口：TrafficStore 不再自己 start，ContentView 也不调，只这里调一次。
    let store = TrafficStore()
    private var statusItem: NSStatusItem!
    private lazy var panel = TrafficPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false
    )
    private var bag = Set<AnyCancellable>()

    /// 状态图标缓存：每次状态变化都新建 NSImage 是浪费，按 symbol 名常驻缓存。
    private var iconCache: [String: NSImage] = [:]

    private enum Layout {
        static let screenInset: CGFloat = 8
        static let anchorGap: CGFloat = 6
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle(_:))
        statusItem.button?.imagePosition = .imageLeading

        panel.contentView = NSHostingView(rootView:
            ContentView(onContentSizeChange: { [weak self] in self?.resizePanelToFitContent() })
                .environmentObject(store)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        )
        panel.backgroundColor = .clear
        panel.title = "校园网流量"
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
        panel.animationBehavior = .utilityWindow
        panel.delegate = self

        // objectWillChange 在变化前触发，defer 一拍再读就是新值。
        store.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.syncButton()
                // 查询完成（loading → ok）时内容会变高，面板若正开着就跟随自适应，
                // 否则新数据会被裁掉或留大片空白。
                self?.resizePanelToFitContent()
            }
        }.store(in: &bag)
        syncButton()
        store.start()
    }

    /// 图标以 TrafficStore.menuIcon 为唯一来源，这里只做缓存。
    private func icon(named name: String) -> NSImage? {
        if let cached = iconCache[name] { return cached }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        if let image { iconCache[name] = image }
        return image
    }

    private func syncButton() {
        guard let button = statusItem?.button else { return }
        button.title = store.menuTitle
        button.image = icon(named: store.menuIcon)
    }

    private func resizePanelToFitContent() {
        guard panel.isVisible, let contentView = panel.contentView else { return }
        contentView.layoutSubtreeIfNeeded()
        let size = contentView.fittingSize
        guard size.width > 0, size.height > 0, contentView.frame.size != size else { return }
        panel.setContentSize(size)
        positionPanel()
    }

    @objc private func toggle(_ sender: Any?) {
        if panel.isVisible {
            panel.orderOut(sender)
        } else {
            panel.contentView?.layoutSubtreeIfNeeded()
            if let size = panel.contentView?.fittingSize { panel.setContentSize(size) }
            positionPanel()
            panel.makeKeyAndOrderFront(sender)
        }
    }

    private func positionPanel() {
        guard let button = statusItem?.button, let window = button.window,
              let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let bounds = screen.visibleFrame.insetBy(dx: Layout.screenInset, dy: Layout.screenInset)
        panel.setFrameOrigin(NSPoint(
            x: min(max(anchor.midX - panel.frame.width / 2, bounds.minX), bounds.maxX - panel.frame.width),
            y: max(bounds.minY, anchor.minY - panel.frame.height - Layout.anchorGap)
        ))
    }

    func windowDidResize(_ notification: Notification) {
        if panel.isVisible { positionPanel() }
    }

    func windowDidResignKey(_ notification: Notification) {
        panel.orderOut(nil)
    }
}

private final class TrafficPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        orderOut(sender)
    }
}
