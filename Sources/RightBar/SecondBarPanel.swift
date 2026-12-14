import AppKit
import Combine
import SwiftUI

/// 他アプリを操作しても絶対に閉じず、フォーカスも奪わず、メニューバー領域にも直接配置できる常設フローティングパネル
final class SecondBarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // メニューバー領域（Y = 0〜38pt）へ直接配置できるよう、macOS標準の画面下押し下げ制約を無効化する
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
}

/// 常設メニューバー一覧パネルのライフサイクルと配置座標を制御するコントローラー
@MainActor
final class SecondBarController {
    private let panel: SecondBarPanel
    private let hostingView: NSHostingView<SecondBarView>
    private let appState: AppState
    private var cancellable: AnyCancellable?

    init(appState: AppState, onOpenSettings: @escaping () -> Void) {
        self.appState = appState

        let rootView = SecondBarView(appState: appState, onOpenSettings: onOpenSettings)
        let hostingView = NSHostingView(rootView: rootView)
        self.hostingView = hostingView

        let panel = SecondBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: appState.barHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // 他アプリを触っても絶対に消えない・メニューバー帯の上にも配置できる必須設定
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = false
        panel.contentView = hostingView
        self.panel = panel

        // 状態変化の直後にレイアウト・表示位置を再計算する
        self.cancellable = appState.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.syncVisibilityAndPosition()
            }
        }

        syncVisibilityAndPosition()
    }

    /// パネルの現在の画面上の配置領域を返す（設定画面のアンカー等に利用）
    var currentPanelFrame: NSRect {
        panel.frame
    }

    /// 表示状態と配置座標を最新化する
    func syncVisibilityAndPosition() {
        guard appState.shouldShowBarNow else {
            if panel.isVisible {
                panel.orderOut(nil)
            }
            return
        }

        repositionPanel()
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    /// 設定された配置モードと接続ディスプレイに応じてパネルを配置する
    func repositionPanel() {
        let targetScreen: NSScreen?
        if appState.activationMode == .builtInScreenAlways {
            targetScreen = ScreenMetrics.builtInScreen()
        } else {
            targetScreen = NSScreen.main ?? NSScreen.screens.first
        }
        guard let screen = targetScreen else { return }

        let metrics = ScreenMetrics.current(for: screen)
        hostingView.layoutSubtreeIfNeeded()

        let targetFrame: NSRect
        switch appState.placementMode {
        case .inMenuBarLeftOfNotch:
            let topBarHeight = metrics.menuBarHeight
            let panelHeight = min(CGFloat(appState.barHeight), max(22.0, topBarHeight - 6.0))
            let y = screen.frame.maxY - (topBarHeight + panelHeight) / 2.0

            if metrics.hasNotch {
                // ノッチ付き画面：左メニュー少し先〜ノッチ左端6pt手前までを綺麗に埋める
                let rightLimitX = screen.frame.minX + metrics.notchLeftX - 6.0
                let leftStartX = screen.frame.minX + appState.frontMenuRightX + CGFloat(appState.leftMenuGap)
                let width = max(90.0, rightLimitX - leftStartX)
                let x = min(leftStartX, rightLimitX - width)

                targetFrame = NSRect(
                    x: x.rounded(),
                    y: y.rounded(),
                    width: width.rounded(),
                    height: panelHeight.rounded()
                )
            } else {
                // ノッチのない外部モニター等では巨大化を防ぎ、中身に合ったコンパクト幅にする
                let minVisibleStatusX = appState.detectedItems
                    .map(\.frame.minX)
                    .filter { $0 > screen.frame.width * 0.45 && $0 < screen.frame.width }
                    .min()
                let rightLimitX = minVisibleStatusX.map { screen.frame.minX + $0 - 8.0 } ?? (screen.frame.maxX - 360.0)
                let leftMinX = screen.frame.minX + appState.frontMenuRightX + CGFloat(appState.leftMenuGap)
                let available = max(160.0, rightLimitX - leftMinX)
                let fitting = min(max(hostingView.fittingSize.width, 160.0), 560.0)
                let width = min(fitting, available)
                let x = max(leftMinX, rightLimitX - width)

                targetFrame = NSRect(
                    x: x.rounded(),
                    y: y.rounded(),
                    width: width.rounded(),
                    height: panelHeight.rounded()
                )
            }

        case .belowMenuBarRight:
            let margin = CGFloat(appState.rightMargin)
            let maxAllowedWidth = max(140, min(560, screen.frame.width - margin * 2))
            let fittingWidth = hostingView.fittingSize.width
            let width = min(max(fittingWidth, 140), maxAllowedWidth)
            let panelHeight = CGFloat(appState.barHeight)

            let topInset = metrics.menuBarHeight
            let y = screen.frame.maxY - topInset - panelHeight - 3.0
            let x = screen.frame.maxX - width - margin

            targetFrame = NSRect(
                x: x.rounded(),
                y: y.rounded(),
                width: width.rounded(),
                height: panelHeight.rounded()
            )
        }

        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
        }
    }
}
