import AppKit
import SwiftUI

/// アプリケーション全体のライフサイクル、ステータスバーアイコン、設定画面およびセカンドバーを管理するデリゲート
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var settingsWindow: NSWindow?
    private var secondBarController: SecondBarController?
    private let appState = AppState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()

        secondBarController = SecondBarController(appState: appState) { [weak self] in
            self?.openSettingsFromSecondBar()
        }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        appState.refreshNow()
        secondBarController?.syncVisibilityAndPosition()
    }

    /// 起動中に再度アプリが開かれた場合、外部モニター接続中でバーが自動オフでもすぐ設定画面を表示する
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        appState.refreshNow()
        appState.reloadSpacingValues()
        openSettingsWindow()
        return true
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "menubar.dock.rectangle", accessibilityDescription: "RightBar")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "RightBar — ノッチ対応メニューバー管理"
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
    }

    private func setupPopover() {
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 480, height: 580)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(
            rootView: SettingsPopoverView(appState: appState)
        )
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        appState.refreshNow()
        appState.reloadSpacingValues()

        if popover.isShown {
            popover.performClose(sender)
            return
        }

        if let button = statusItem.button, isStatusButtonVisible(button) {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        } else {
            openSettingsWindow()
        }
    }

    /// バー上の設定ボタンから設定画面を開く
    private func openSettingsFromSecondBar() {
        appState.refreshNow()
        appState.reloadSpacingValues()

        if let button = statusItem.button, isStatusButtonVisible(button) {
            if popover.isShown {
                popover.performClose(nil)
            } else {
                NSApp.activate(ignoringOtherApps: true)
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            }
        } else {
            openSettingsWindow()
        }
    }

    private func isStatusButtonVisible(_ button: NSStatusBarButton) -> Bool {
        guard let window = button.window else { return false }
        let frame = window.frame
        guard frame.width > 0 else { return false }
        let metrics = ScreenMetrics.current(for: window.screen)
        if metrics.hasNotch {
            return frame.minX >= metrics.notchRightX
        }
        return frame.minX >= 0
    }

    private func openSettingsWindow() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 580),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = "RightBar 設定"
            window.isReleasedWhenClosed = false
            window.level = .floating
            window.contentViewController = NSHostingController(
                rootView: SettingsPopoverView(appState: appState)
            )
            self.settingsWindow = window
        }

        guard let window = settingsWindow else { return }

        if appState.shouldShowBarNow, let barFrame = secondBarController?.currentPanelFrame, barFrame.width > 0 {
            let x = max(20, barFrame.maxX - window.frame.width)
            let y = max(40, barFrame.minY - window.frame.height - 8)
            window.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            window.center()
        }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
