import AppKit
import ApplicationServices

/// メニューバー上で検出されたステータス項目を表すモデル
struct DetectedStatusItem: Identifiable {
    let id: String
    let pid: pid_t
    let appName: String
    let bundleIdentifier: String?
    let appIcon: NSImage?
    let symbolName: String?
    let shortText: String?
    let title: String
    let frame: CGRect
    let axElement: AXUIElement?
    let isOverflowingNotch: Bool

    /// ノッチ右側（またはノッチなし画面の可視メニューバー内）に確実に表示されているか
    var isVisiblyPlacedOnRight: Bool {
        !isOverflowingNotch && frame.width > 1 && frame.height > 1
    }
}

/// Accessibility API を利用して各アプリのメニューバー項目・左メニュー幅を検出し、クリック操作を中継するスキャナー
enum MenuBarScanner {
    private static let systemMenuBundleIds: Set<String> = [
        "com.apple.controlcenter",
        "com.apple.systemuiserver",
        "com.apple.TextInputMenuAgent",
        "com.apple.Siri",
        "com.apple.Spotlight",
        "com.apple.WeatherMenu",
        "com.apple.MenuBarAgent"
    ]

    /// システム系メニューバープロセスかどうかを判定する
    static func isSystemProcess(bundleId: String?) -> Bool {
        guard let bundleId else { return false }
        return systemMenuBundleIds.contains(bundleId) || bundleId.hasPrefix("com.apple.controlcenter.")
    }

    /// アクセシビリティ権限が付与されているか確認する
    static func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    /// システムのアクセシビリティ許可ダイアログを表示する
    static func requestTrustPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// システム設定のアクセシビリティ権限画面を開く
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// フロントアプリの左側アプリメニューの右端X座標を計測する
    static func measureFrontmostMenuRightEdge(maxLimitX: CGFloat, fallback: CGFloat = 460.0) -> CGFloat {
        let safeFallback = max(80.0, min(fallback, maxLimitX - 80.0))
        guard isTrusted(), let frontApp = NSWorkspace.shared.frontmostApplication else {
            return safeFallback
        }

        let axApp = AXUIElementCreateApplication(frontApp.processIdentifier)
        var menuBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
              let menuBar = menuBarRef else {
            return safeFallback
        }

        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            menuBar as! AXUIElement,
            kAXChildrenAttribute as CFString,
            &childrenRef
        ) == .success,
        let children = childrenRef as? [AXUIElement] else {
            return safeFallback
        }

        var maxRightX: CGFloat = 0
        for child in children {
            let frame = readFrame(of: child)
            if frame.width > 0 && frame.minX >= 0 && frame.maxX <= maxLimitX {
                maxRightX = max(maxRightX, frame.maxX)
            }
        }

        return maxRightX > 40.0 ? maxRightX : safeFallback
    }

    /// 現在のメニューバー項目を走査し、画面左から右の順序で返す
    static func scanItems(metrics: ScreenMetrics) -> [DetectedStatusItem] {
        guard isTrusted() else { return [] }

        let selfBundleId = Bundle.main.bundleIdentifier
        var results: [DetectedStatusItem] = []

        for app in NSWorkspace.shared.runningApplications {
            let bundleId = app.bundleIdentifier
            guard app.activationPolicy != .prohibited || bundleId == "com.apple.MenuBarAgent" else {
                continue
            }
            if let selfBundleId, bundleId == selfBundleId {
                continue
            }

            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            var extrasBarRef: CFTypeRef?
            let barErr = AXUIElementCopyAttributeValue(axApp, "AXExtrasMenuBar" as CFString, &extrasBarRef)
            guard barErr == .success, let barElement = extrasBarRef else {
                continue
            }

            var childrenRef: CFTypeRef?
            let childrenErr = AXUIElementCopyAttributeValue(
                barElement as! AXUIElement,
                kAXChildrenAttribute as CFString,
                &childrenRef
            )
            guard childrenErr == .success, let children = childrenRef as? [AXUIElement] else {
                continue
            }

            let appName = app.localizedName ?? bundleId ?? "不明なアプリ"
            let appIcon = app.icon
            let isSystemItem = isSystemProcess(bundleId: bundleId)

            for (index, element) in children.enumerated() {
                let frame = readFrame(of: element)

                // システムプロセスの非表示ダミー要素は除外し、サードパーティの折りたたみ中(0サイズ)要素は保持する
                if isSystemItem {
                    guard frame.width > 1 && frame.height > 1 else { continue }
                }

                let rawTitle = readStringAttribute(kAXTitleAttribute as CFString, from: element) ?? ""
                let rawDesc = readStringAttribute(kAXDescriptionAttribute as CFString, from: element) ?? ""
                let rawId = readStringAttribute(kAXIdentifierAttribute as CFString, from: element) ?? ""
                let rawValue = readStringAttribute(kAXValueAttribute as CFString, from: element) ?? ""

                let displayTitle = !rawTitle.isEmpty ? rawTitle : (!rawDesc.isEmpty ? rawDesc : appName)

                let (symbolName, shortText) = resolveSystemAppearance(
                    bundleId: bundleId,
                    appName: appName,
                    title: rawTitle,
                    description: rawDesc,
                    identifier: rawId,
                    value: rawValue
                )

                // ノッチ右側に収まりきらなかった（折りたたみ／退避／ノッチ干渉）項目かどうかを判定
                let isZeroSizeCollapsed = frame.width <= 1 || frame.height <= 1
                let isOffscreenVertical = frame.minY < -1 || frame.minY >= metrics.menuBarHeight
                let isOffscreenHorizontal = frame.maxX <= 0 || frame.minX >= metrics.screenWidth
                let isInOrLeftOfNotch = metrics.hasNotch && frame.minX < metrics.notchRightX

                let isOverflowing = isZeroSizeCollapsed || isOffscreenVertical || isOffscreenHorizontal || isInOrLeftOfNotch

                let item = DetectedStatusItem(
                    id: "\(app.processIdentifier)-\(index)-\(Int(frame.origin.x))",
                    pid: app.processIdentifier,
                    appName: appName,
                    bundleIdentifier: bundleId,
                    appIcon: appIcon,
                    symbolName: symbolName,
                    shortText: shortText,
                    title: displayTitle,
                    frame: frame,
                    axElement: element,
                    isOverflowingNotch: isOverflowing
                )
                results.append(item)
            }
        }

        // 左から右のX座標昇順で並べる（バー内で純正メニューバーと同じ左右関係を保つため）
        return results.sorted { lhs, rhs in
            if lhs.frame.origin.x != rhs.frame.origin.x {
                return lhs.frame.origin.x < rhs.frame.origin.x
            }
            if lhs.pid != rhs.pid {
                return lhs.pid < rhs.pid
            }
            return lhs.id < rhs.id
        }
    }

    /// 検出されたメニューバー項目に対してクリック操作を中継する
    static func triggerItem(_ item: DetectedStatusItem, metrics: ScreenMetrics = ScreenMetrics.current()) {
        if let element = item.axElement, performClickOrMenu(on: element) {
            return
        }

        // キャッシュ補完アイテムの場合は現在のPIDから対象要素を再取得して試行する
        if performClickForApp(pid: item.pid, preferredTitle: item.title) {
            return
        }

        // `<` シェブロンの中に隠れている場合、システム側の折りたたみ矢印を一度開いてからクリックを再送する
        if triggerOverflowChevron(metrics: metrics) {
            let targetPid = item.pid
            let targetTitle = item.title
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if !performClickForApp(pid: targetPid, preferredTitle: targetTitle) {
                    NSRunningApplication(processIdentifier: targetPid)?.activate()
                }
            }
            return
        }

        // フォールバック：対象アプリを前面へアクティブ化する
        NSRunningApplication(processIdentifier: item.pid)?.activate()
    }

    private static func performClickOrMenu(on element: AXUIElement) -> Bool {
        if AXUIElementPerformAction(element, kAXPressAction as CFString) == .success {
            return true
        }
        if AXUIElementPerformAction(element, "AXShowMenu" as CFString) == .success {
            return true
        }
        return false
    }

    private static func performClickForApp(pid: pid_t, preferredTitle: String) -> Bool {
        let axApp = AXUIElementCreateApplication(pid)
        var extrasBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, "AXExtrasMenuBar" as CFString, &extrasBarRef) == .success,
              let barElement = extrasBarRef else {
            return false
        }

        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            barElement as! AXUIElement,
            kAXChildrenAttribute as CFString,
            &childrenRef
        ) == .success,
        let children = childrenRef as? [AXUIElement], !children.isEmpty else {
            return false
        }

        // タイトル一致があれば優先してクリック
        for child in children {
            let title = readStringAttribute(kAXTitleAttribute as CFString, from: child)
                ?? readStringAttribute(kAXDescriptionAttribute as CFString, from: child)
                ?? ""
            if title == preferredTitle && performClickOrMenu(on: child) {
                return true
            }
        }

        // 一致しない場合は最初の要素を試す
        if let first = children.first {
            return performClickOrMenu(on: first)
        }
        return false
    }

    /// MenuBarAgent / ControlCenter からノッチ右端付近の折りたたみシェブロン（`<`）を探して押す
    private static func triggerOverflowChevron(metrics: ScreenMetrics) -> Bool {
        let targetBundleIds = ["com.apple.MenuBarAgent", "com.apple.controlcenter"]
        let minChevronX: CGFloat = metrics.hasNotch ? (metrics.notchRightX - 10.0) : (metrics.screenWidth * 0.4)
        let maxChevronX: CGFloat = metrics.hasNotch ? (metrics.notchRightX + 60.0) : (metrics.screenWidth * 0.85)

        for app in NSWorkspace.shared.runningApplications {
            guard let bundleId = app.bundleIdentifier, targetBundleIds.contains(bundleId) else {
                continue
            }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)

            for barAttr in ["AXExtrasMenuBar", kAXMenuBarAttribute] {
                var barRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(axApp, barAttr as CFString, &barRef) == .success,
                      let barElement = barRef else {
                    continue
                }
                var childrenRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(
                    barElement as! AXUIElement,
                    kAXChildrenAttribute as CFString,
                    &childrenRef
                ) == .success,
                let children = childrenRef as? [AXUIElement] else {
                    continue
                }

                // キーワードに一致する要素を優先
                for child in children {
                    let frame = readFrame(of: child)
                    guard frame.width > 1 && frame.height > 1 else { continue }
                    let meta = [
                        readStringAttribute(kAXIdentifierAttribute as CFString, from: child) ?? "",
                        readStringAttribute(kAXDescriptionAttribute as CFString, from: child) ?? "",
                        readStringAttribute(kAXTitleAttribute as CFString, from: child) ?? ""
                    ].joined(separator: " ").lowercased()

                    if meta.contains("chevron") || meta.contains("overflow") || meta.contains("more") || meta.contains("折りたた") || meta.contains("すべて表示") {
                        if AXUIElementPerformAction(child, kAXPressAction as CFString) == .success {
                            return true
                        }
                    }
                }

                // ノッチ右端付近に位置する小型ボタンをフォールバック候補にする
                for child in children {
                    let frame = readFrame(of: child)
                    if frame.width > 4 && frame.width <= 44 && frame.minX >= minChevronX && frame.minX <= maxChevronX {
                        if AXUIElementPerformAction(child, kAXPressAction as CFString) == .success {
                            return true
                        }
                    }
                }
            }
        }
        return false
    }

    /// システム系ステータス項目の識別用 SF Symbol または短縮テキストを解決する
    private static func resolveSystemAppearance(
        bundleId: String?,
        appName: String,
        title: String,
        description: String,
        identifier: String,
        value: String
    ) -> (symbolName: String?, shortText: String?) {
        guard isSystemProcess(bundleId: bundleId) else {
            return (nil, nil)
        }

        if bundleId == "com.apple.TextInputMenuAgent" {
            let candidates = [title, value, description]
            for text in candidates {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && trimmed.count <= 2 {
                    return (nil, trimmed)
                }
            }
            return ("character.textbox", nil)
        }

        let combined = [identifier, description, title, value, appName]
            .joined(separator: " ")
            .lowercased()

        if combined.contains("wi-fi") || combined.contains("wifi") {
            return ("wifi", nil)
        }
        if combined.contains("bluetooth") {
            return ("dot.radiowaves.right", nil)
        }
        if combined.contains("sound") || combined.contains("audio") || combined.contains("volume") || combined.contains("音量") || combined.contains("サウンド") {
            return ("speaker.wave.2.fill", nil)
        }
        if combined.contains("battery") || combined.contains("バッテリー") {
            return ("battery.75percent", nil)
        }
        if combined.contains("mirror") || combined.contains("airplay") || combined.contains("ミラーリング") {
            return ("rectangle.on.rectangle", nil)
        }
        if combined.contains("display") || combined.contains("brightness") || combined.contains("ディスプレイ") || combined.contains("輝度") {
            return ("sun.max.fill", nil)
        }
        if combined.contains("now playing") || combined.contains("nowplaying") || combined.contains("media") || combined.contains("再生") || combined.contains("メディア") {
            return ("play.circle", nil)
        }
        if combined.contains("focus") || combined.contains("do not disturb") || combined.contains("集中") {
            return ("moon.fill", nil)
        }
        if combined.contains("clock") || combined.contains("date") || combined.contains("時計") || combined.contains("日時") {
            return ("clock", nil)
        }
        if combined.contains("siri") || bundleId == "com.apple.Siri" {
            return ("mic.fill", nil)
        }
        if combined.contains("spotlight") || combined.contains("search") || combined.contains("検索") || bundleId == "com.apple.Spotlight" {
            return ("magnifyingglass", nil)
        }
        if combined.contains("airdrop") {
            return ("airplayaudio", nil)
        }
        if combined.contains("weather") || combined.contains("天気") || bundleId == "com.apple.WeatherMenu" {
            return ("cloud.sun.fill", nil)
        }
        if combined.contains("control center") || combined.contains("controlcenter") || combined.contains("bento") || combined.contains("コントロールセンター") {
            return ("switch.2", nil)
        }

        return (nil, nil)
    }

    private static func readFrame(of element: AXUIElement) -> CGRect {
        var pos = CGPoint.zero
        var size = CGSize.zero

        var posRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
           let val = posRef,
           CFGetTypeID(val) == AXValueGetTypeID() {
            AXValueGetValue(val as! AXValue, .cgPoint, &pos)
        }

        var sizeRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
           let val = sizeRef,
           CFGetTypeID(val) == AXValueGetTypeID() {
            AXValueGetValue(val as! AXValue, .cgSize, &size)
        }

        return CGRect(origin: pos, size: size)
    }

    private static func readStringAttribute(_ attribute: CFString, from element: AXUIElement) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else {
            return nil
        }
        return ref as? String
    }
}
