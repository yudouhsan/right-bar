import AppKit
import CoreGraphics

/// 画面全体の横幅・メニューバー高さ・ノッチ寸法および内蔵／外部ディスプレイ判定を保持する構造体
struct ScreenMetrics: Equatable {
    let displayName: String
    let isBuiltInDisplay: Bool
    let hasExternalDisplayConnected: Bool
    let screenWidth: CGFloat
    let menuBarHeight: CGFloat
    let hasNotch: Bool
    let notchLeftX: CGFloat
    let notchRightX: CGFloat
    let notchWidth: CGFloat
    let rightAvailableWidth: CGFloat
    let screenFrame: CGRect

    /// 指定スクリーン（省略時はメインまたは先頭スクリーン）から現在の寸法を計測する
    static func current(for screen: NSScreen? = nil) -> ScreenMetrics {
        let hasExternal = NSScreen.screens.contains { candidate in
            guard let id = displayID(of: candidate) else { return false }
            return CGDisplayIsBuiltin(id) == 0
        }

        guard let target = screen ?? NSScreen.main ?? NSScreen.screens.first else {
            return ScreenMetrics(
                displayName: "Display",
                isBuiltInDisplay: false,
                hasExternalDisplayConnected: hasExternal,
                screenWidth: 1440,
                menuBarHeight: 24,
                hasNotch: false,
                notchLeftX: 0,
                notchRightX: 0,
                notchWidth: 0,
                rightAvailableWidth: 1440,
                screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900)
            )
        }

        let isBuiltIn = displayID(of: target).map { CGDisplayIsBuiltin($0) != 0 } ?? false
        let frame = target.frame
        let safeTop = target.safeAreaInsets.top
        let fallbackMenuHeight = max(24.0, frame.maxY - target.visibleFrame.maxY)
        let menuBarHeight = safeTop > 0 ? safeTop : fallbackMenuHeight

        let auxLeft = target.auxiliaryTopLeftArea
        let auxRight = target.auxiliaryTopRightArea
        let hasNotch = safeTop > 0 && auxLeft != nil && auxRight != nil

        let notchLeftX = auxLeft?.maxX ?? 0
        let notchRightX = auxRight?.minX ?? 0
        let notchWidth = hasNotch ? max(0, notchRightX - notchLeftX) : 0
        let rightAvailableWidth = auxRight?.width ?? frame.width

        return ScreenMetrics(
            displayName: target.localizedName,
            isBuiltInDisplay: isBuiltIn,
            hasExternalDisplayConnected: hasExternal,
            screenWidth: frame.width,
            menuBarHeight: menuBarHeight,
            hasNotch: hasNotch,
            notchLeftX: notchLeftX,
            notchRightX: notchRightX,
            notchWidth: notchWidth,
            rightAvailableWidth: rightAvailableWidth,
            screenFrame: frame
        )
    }

    /// 内蔵ディスプレイ（MacBook 本体画面）を返す
    static func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { candidate in
            guard let id = displayID(of: candidate) else { return false }
            return CGDisplayIsBuiltin(id) != 0
        }
    }

    private static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
