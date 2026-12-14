import AppKit
import Combine
import Foundation

/// ディスプレイ構成に応じたバーの自動表示ルール
enum DisplayActivationMode: String, CaseIterable, Identifiable {
    case builtInOnly = "builtInOnly"
    case builtInScreenAlways = "builtInScreen"
    case allDisplays = "allDisplays"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .builtInOnly:
            return "ノートPC単体の時だけ"
        case .builtInScreenAlways:
            return "内蔵ディスプレイ上のみ"
        case .allDisplays:
            return "すべての画面で表示"
        }
    }

    var subtitle: String {
        switch self {
        case .builtInOnly:
            return "外部モニター接続時は自動で隠す（推奨）"
        case .builtInScreenAlways:
            return "外部モニター使用時もノートPC画面側にだけ出す"
        case .allDisplays:
            return "外部モニター上にもコンパクトに表示する"
        }
    }

    var iconName: String {
        switch self {
        case .builtInOnly:
            return "laptopcomputer"
        case .builtInScreenAlways:
            return "macbook"
        case .allDisplays:
            return "display.2"
        }
    }
}

/// セカンドバーの配置場所モード
enum BarPlacementMode: String, CaseIterable, Identifiable {
    case inMenuBarLeftOfNotch = "inMenuBar"
    case belowMenuBarRight = "belowMenuBar"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .inMenuBarLeftOfNotch:
            return "メニューバー内（ノッチ左側）"
        case .belowMenuBarRight:
            return "メニューバー直下（2段目）"
        }
    }
}

/// セカンドバーに表示するメニューバー項目の絞り込みモード
enum ItemFilterMode: String, CaseIterable, Identifiable {
    case overflowOnly = "overflow"
    case allItems = "all"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overflowOnly:
            return "右側に収まらない項目のみ（推奨）"
        case .allItems:
            return "すべてのメニューバー項目"
        }
    }

    var subtitle: String {
        switch self {
        case .overflowOnly:
            return "ノッチ右側から溢れた分だけ左側バーへ詰め込む"
        case .allItems:
            return "検出した全メニューバー項目を左側バーにも並べる"
        }
    }
}

/// `<` 閉鎖等で一時的に隠れてしまったはみ出し項目を記憶保持するためのレコード
struct RememberedOverflowRecord: Codable, Hashable {
    let bundleId: String
    let title: String
    let symbolName: String?
    let shortText: String?

    /// 重複排除・解除判定用の一意キー（システム項目はタイトルも含めて識別）
    var identityKey: String {
        if MenuBarScanner.isSystemProcess(bundleId: bundleId) {
            return "\(bundleId)|\(title)"
        }
        return bundleId
    }
}

/// ピン留めされたアプリケーションのメタ情報
struct PinnedAppInfo: Identifiable {
    let path: String
    let name: String
    let icon: NSImage?

    var id: String { path }
}

/// アプリ全体の状態管理・設定永続化・定期スキャン・アイコン並び順管理を担うクラス
@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let isSecondBarEnabled = "rightbar.isSecondBarEnabled"
        static let activationMode = "rightbar.activationMode"
        static let placementMode = "rightbar.placementMode"
        static let leftMenuGap = "rightbar.leftMenuGap"
        static let filterMode = "rightbar.filterMode"
        static let showClockInSecondBar = "rightbar.showClockInSecondBar"
        static let barHeight = "rightbar.barHeight"
        static let barOpacity = "rightbar.barOpacity"
        static let rightMargin = "rightbar.rightMargin"
        static let pinnedAppPaths = "rightbar.pinnedAppPaths"
        static let rememberedOverflow = "rightbar.rememberedOverflow"
        static let customItemOrder = "rightbar.customItemOrder"
        static let hiddenItemKeys = "rightbar.hiddenItemKeys"
    }

    @Published var isSecondBarEnabled: Bool {
        didSet { UserDefaults.standard.set(isSecondBarEnabled, forKey: Keys.isSecondBarEnabled) }
    }

    @Published var activationMode: DisplayActivationMode {
        didSet {
            UserDefaults.standard.set(activationMode.rawValue, forKey: Keys.activationMode)
            refreshNow()
        }
    }

    @Published var placementMode: BarPlacementMode {
        didSet { UserDefaults.standard.set(placementMode.rawValue, forKey: Keys.placementMode) }
    }

    @Published var leftMenuGap: Double {
        didSet { UserDefaults.standard.set(leftMenuGap, forKey: Keys.leftMenuGap) }
    }

    @Published var filterMode: ItemFilterMode {
        didSet { UserDefaults.standard.set(filterMode.rawValue, forKey: Keys.filterMode) }
    }

    @Published var showClockInSecondBar: Bool {
        didSet {
            UserDefaults.standard.set(showClockInSecondBar, forKey: Keys.showClockInSecondBar)
            updateClockText()
        }
    }

    @Published var barHeight: Double {
        didSet { UserDefaults.standard.set(barHeight, forKey: Keys.barHeight) }
    }

    @Published var barOpacity: Double {
        didSet { UserDefaults.standard.set(barOpacity, forKey: Keys.barOpacity) }
    }

    @Published var rightMargin: Double {
        didSet { UserDefaults.standard.set(rightMargin, forKey: Keys.rightMargin) }
    }

    @Published var pinnedAppPaths: [String] {
        didSet { UserDefaults.standard.set(pinnedAppPaths, forKey: Keys.pinnedAppPaths) }
    }

    @Published var customItemOrder: [String] {
        didSet { UserDefaults.standard.set(customItemOrder, forKey: Keys.customItemOrder) }
    }

    @Published var hiddenItemKeys: Set<String> {
        didSet { UserDefaults.standard.set(Array(hiddenItemKeys), forKey: Keys.hiddenItemKeys) }
    }

    @Published var metrics: ScreenMetrics
    @Published var currentSpacing: Int?
    @Published var currentPadding: Int?
    @Published var draftSpacing: Double
    @Published var draftPadding: Double
    @Published var isAXTrusted: Bool
    @Published var frontMenuRightX: CGFloat = 460.0
    @Published var detectedItems: [DetectedStatusItem] = []
    @Published var rememberedOverflow: [RememberedOverflowRecord] = []
    @Published var statusMessage: String?
    @Published var currentTimeText: String = ""

    private var refreshTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private static let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d(E) HH:mm"
        return f
    }()

    init() {
        let defaults = UserDefaults.standard
        let savedEnabled = defaults.object(forKey: Keys.isSecondBarEnabled) as? Bool ?? true
        let savedActivationRaw = defaults.string(forKey: Keys.activationMode) ?? DisplayActivationMode.builtInOnly.rawValue
        let savedActivation = DisplayActivationMode(rawValue: savedActivationRaw) ?? .builtInOnly
        let savedPlacementRaw = defaults.string(forKey: Keys.placementMode) ?? BarPlacementMode.inMenuBarLeftOfNotch.rawValue
        let savedPlacement = BarPlacementMode(rawValue: savedPlacementRaw) ?? .inMenuBarLeftOfNotch
        let savedLeftGap = defaults.object(forKey: Keys.leftMenuGap) as? Double ?? 20.0
        let savedFilterRaw = defaults.string(forKey: Keys.filterMode) ?? ItemFilterMode.overflowOnly.rawValue
        let savedFilter = ItemFilterMode(rawValue: savedFilterRaw) ?? .overflowOnly
        let savedClock = defaults.bool(forKey: Keys.showClockInSecondBar)
        let savedHeight = defaults.object(forKey: Keys.barHeight) as? Double ?? 28.0
        let savedOpacity = defaults.object(forKey: Keys.barOpacity) as? Double ?? 0.92
        let savedMargin = defaults.object(forKey: Keys.rightMargin) as? Double ?? 8.0
        let savedPinned = defaults.stringArray(forKey: Keys.pinnedAppPaths) ?? []
        let savedRemembered = Self.loadRememberedOverflow(from: defaults)
        let savedOrder = defaults.stringArray(forKey: Keys.customItemOrder) ?? []
        let savedHidden = Set(defaults.stringArray(forKey: Keys.hiddenItemKeys) ?? [])

        self.isSecondBarEnabled = savedEnabled
        self.activationMode = savedActivation
        self.placementMode = savedPlacement
        self.leftMenuGap = min(64.0, max(8.0, savedLeftGap))
        self.filterMode = savedFilter
        self.showClockInSecondBar = savedClock
        self.barHeight = min(36.0, max(22.0, savedHeight))
        self.barOpacity = min(1.0, max(0.5, savedOpacity))
        self.rightMargin = min(40.0, max(0.0, savedMargin))
        self.pinnedAppPaths = savedPinned
        self.rememberedOverflow = savedRemembered
        self.customItemOrder = savedOrder
        self.hiddenItemKeys = savedHidden

        let initialMetrics = Self.resolveMetrics(for: savedActivation)
        self.metrics = initialMetrics

        let spacingValues = SpacingController.readCurrentValues()
        self.currentSpacing = spacingValues.spacing
        self.currentPadding = spacingValues.padding
        self.draftSpacing = Double(spacingValues.spacing ?? 6)
        self.draftPadding = Double(spacingValues.padding ?? 6)

        let trusted = MenuBarScanner.isTrusted()
        self.isAXTrusted = trusted
        let limitX = initialMetrics.hasNotch ? initialMetrics.notchLeftX : (initialMetrics.screenWidth * 0.65)
        self.frontMenuRightX = MenuBarScanner.measureFrontmostMenuRightEdge(maxLimitX: limitX)
        if trusted {
            let live = MenuBarScanner.scanItems(metrics: initialMetrics)
            let merged = mergeWithRememberedOverflow(liveItems: live)
            self.detectedItems = merged
            syncCustomOrder(with: merged)
        }

        updateClockText()
        startMonitoring()
    }

    deinit {
        refreshTimer?.invalidate()
        for token in observers {
            NotificationCenter.default.removeObserver(token)
            NSWorkspace.shared.notificationCenter.removeObserver(token)
        }
    }

    /// 現在のディスプレイ状態と設定ルールに基づき、バーを表示すべきかどうかを返す
    var shouldShowBarNow: Bool {
        guard isSecondBarEnabled else { return false }
        switch activationMode {
        case .builtInOnly:
            return !metrics.hasExternalDisplayConnected && metrics.isBuiltInDisplay
        case .builtInScreenAlways:
            return ScreenMetrics.builtInScreen() != nil
        case .allDisplays:
            return true
        }
    }

    /// 並び替え・非表示管理画面に表示する全検出項目（カスタム順適用済み）
    var manageableItems: [DetectedStatusItem] {
        sortedByCustomOrder(detectedItems)
    }

    /// 実際にバーへ描画するステータス項目（フィルタ＋非表示除外＋カスタム順適用済み）
    var displayedStatusItems: [DetectedStatusItem] {
        let filtered: [DetectedStatusItem]
        switch filterMode {
        case .allItems:
            filtered = detectedItems
        case .overflowOnly:
            filtered = detectedItems.filter(\.isOverflowingNotch)
        }
        let visible = filtered.filter { !hiddenItemKeys.contains(itemOrderKey(for: $0)) }
        return sortedByCustomOrder(visible)
    }

    /// ノッチにはみ出している項目数
    var overflowingCount: Int {
        detectedItems.filter(\.isOverflowingNotch).count
    }

    /// ピン留めされたアプリの表示用情報一覧
    var pinnedApps: [PinnedAppInfo] {
        pinnedAppPaths.map { path in
            let url = URL(fileURLWithPath: path)
            let name = url.deletingPathExtension().lastPathComponent
            let icon = NSWorkspace.shared.icon(forFile: path)
            return PinnedAppInfo(path: path, name: name, icon: icon)
        }
    }

    /// ステータス項目の並び順・非表示管理用の一意キーを返す
    func itemOrderKey(for item: DetectedStatusItem) -> String {
        if let bundleId = item.bundleIdentifier {
            return identityKey(bundleId: bundleId, title: item.title)
        }
        return item.appName
    }

    /// 指定キーの項目が非表示設定になっているか
    func isItemHidden(key: String) -> Bool {
        hiddenItemKeys.contains(key)
    }

    /// 表示／非表示を切り替える
    func toggleItemHidden(key: String) {
        if hiddenItemKeys.contains(key) {
            hiddenItemKeys.remove(key)
        } else {
            hiddenItemKeys.insert(key)
        }
    }

    /// ドラッグ＆ドロップ（.onMove）による並び替え
    func moveManageableItems(from source: IndexSet, to destination: Int) {
        var keys = manageableItems.map { itemOrderKey(for: $0) }
        keys.move(fromOffsets: source, toOffset: destination)
        let movedSet = Set(keys)
        customItemOrder = keys + customItemOrder.filter { !movedSet.contains($0) }
    }

    /// ボタン操作による1ステップ上下移動
    func moveItemStep(key: String, offset: Int) {
        var keys = manageableItems.map { itemOrderKey(for: $0) }
        guard let currentIndex = keys.firstIndex(of: key) else { return }
        let targetIndex = max(0, min(keys.count - 1, currentIndex + offset))
        guard targetIndex != currentIndex else { return }
        let movedKey = keys.remove(at: currentIndex)
        keys.insert(movedKey, at: targetIndex)
        let movedSet = Set(keys)
        customItemOrder = keys + customItemOrder.filter { !movedSet.contains($0) }
    }

    /// カスタム並び順と非表示設定をリセットする
    func resetItemOrder() {
        customItemOrder = []
        hiddenItemKeys = []
        syncCustomOrder(with: detectedItems)
        statusMessage = "アイコンの並び順と非表示設定を標準に戻しました。"
    }

    /// フロントアプリの左メニュー右端座標のみを即座に再計測する
    func refreshMenuEdgeOnly() {
        let currentMetrics = Self.resolveMetrics(for: activationMode)
        metrics = currentMetrics
        let trusted = MenuBarScanner.isTrusted()
        isAXTrusted = trusted
        // 自分自身の設定ウィンドウが開いている間は左メニュー位置が極端に縮まないよう維持する
        if let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           frontBundle == Bundle.main.bundleIdentifier {
            return
        }
        let limitX = currentMetrics.hasNotch ? currentMetrics.notchLeftX : (currentMetrics.screenWidth * 0.65)
        frontMenuRightX = MenuBarScanner.measureFrontmostMenuRightEdge(maxLimitX: limitX)
    }

    /// 画面寸法・権限・左メニュー端・メニューバー項目の再スキャンを実行
    func refreshNow() {
        let newMetrics = Self.resolveMetrics(for: activationMode)
        metrics = newMetrics
        let trusted = MenuBarScanner.isTrusted()
        isAXTrusted = trusted

        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != Bundle.main.bundleIdentifier {
            let limitX = newMetrics.hasNotch ? newMetrics.notchLeftX : (newMetrics.screenWidth * 0.65)
            frontMenuRightX = MenuBarScanner.measureFrontmostMenuRightEdge(maxLimitX: limitX)
        }

        if trusted {
            let live = MenuBarScanner.scanItems(metrics: newMetrics)
            let merged = mergeWithRememberedOverflow(liveItems: live)
            detectedItems = merged
            syncCustomOrder(with: merged)
        } else {
            detectedItems = []
        }
        updateClockText()
    }

    /// 記憶していたはみ出し項目キャッシュをリセットする
    func clearRememberedOverflow() {
        rememberedOverflow = []
        saveRememberedOverflow()
        refreshNow()
        statusMessage = "記憶したはみ出し履歴をリセットしました。"
    }

    private static func resolveMetrics(for mode: DisplayActivationMode) -> ScreenMetrics {
        if mode == .builtInScreenAlways, let builtIn = ScreenMetrics.builtInScreen() {
            return ScreenMetrics.current(for: builtIn)
        }
        return ScreenMetrics.current()
    }

    /// 検出された新しい項目をカスタム順序リストの末尾へ登録する
    private func syncCustomOrder(with items: [DetectedStatusItem]) {
        var updated = customItemOrder
        var seen = Set(updated)
        var changed = false

        for item in items {
            let key = itemOrderKey(for: item)
            if !seen.contains(key) {
                updated.append(key)
                seen.insert(key)
                changed = true
            }
        }

        if changed {
            customItemOrder = updated
        }
    }

    /// `customItemOrder` に基づいて安定ソートする
    private func sortedByCustomOrder(_ items: [DetectedStatusItem]) -> [DetectedStatusItem] {
        var orderMap: [String: Int] = [:]
        for (index, key) in customItemOrder.enumerated() where orderMap[key] == nil {
            orderMap[key] = index
        }

        return items.enumerated().sorted { lhs, rhs in
            let lKey = itemOrderKey(for: lhs.element)
            let rKey = itemOrderKey(for: rhs.element)
            let lOrder = orderMap[lKey]
            let rOrder = orderMap[rKey]

            switch (lOrder, rOrder) {
            case let (l?, r?):
                if l != r { return l < r }
                return lhs.offset < rhs.offset
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    /// Sticky Overflow Cache とライブ検出結果を統合し、`<` 閉鎖で隠れた項目も保持する
    private func mergeWithRememberedOverflow(liveItems: [DetectedStatusItem]) -> [DetectedStatusItem] {
        var updatedRecords = rememberedOverflow

        var visibleOnRightKeys = Set<String>()
        var liveKeys = Set<String>()

        for item in liveItems {
            guard let bundleId = item.bundleIdentifier else { continue }
            let key = identityKey(bundleId: bundleId, title: item.title)
            liveKeys.insert(key)

            if item.isVisiblyPlacedOnRight {
                visibleOnRightKeys.insert(key)
            }
        }

        // 右側に収まったものは記憶キャッシュから削除（重複表示を防ぐ）
        updatedRecords.removeAll { visibleOnRightKeys.contains($0.identityKey) }

        // 今回溢れていると検出された項目はキャッシュへ追加・最新化
        for item in liveItems where item.isOverflowingNotch {
            guard let bundleId = item.bundleIdentifier else { continue }
            let record = RememberedOverflowRecord(
                bundleId: bundleId,
                title: item.title,
                symbolName: item.symbolName,
                shortText: item.shortText
            )
            if let existingIndex = updatedRecords.firstIndex(where: { $0.identityKey == record.identityKey }) {
                updatedRecords[existingIndex] = record
            } else {
                updatedRecords.append(record)
            }
        }

        if updatedRecords != rememberedOverflow {
            rememberedOverflow = updatedRecords
            saveRememberedOverflow()
        }

        var runningByBundle: [String: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications {
            if let bundleId = app.bundleIdentifier, runningByBundle[bundleId] == nil {
                runningByBundle[bundleId] = app
            }
        }

        var merged = liveItems
        for record in updatedRecords {
            if liveKeys.contains(record.identityKey) {
                continue
            }
            guard let app = runningByBundle[record.bundleId] else {
                continue
            }
            let appName = app.localizedName ?? record.bundleId
            let cachedItem = DetectedStatusItem(
                id: "cached-\(app.processIdentifier)-\(record.identityKey)",
                pid: app.processIdentifier,
                appName: appName,
                bundleIdentifier: record.bundleId,
                appIcon: app.icon,
                symbolName: record.symbolName,
                shortText: record.shortText,
                title: record.title.isEmpty ? appName : record.title,
                frame: .zero,
                axElement: nil,
                isOverflowingNotch: true
            )
            merged.append(cachedItem)
        }

        return merged
    }

    private func identityKey(bundleId: String, title: String) -> String {
        if MenuBarScanner.isSystemProcess(bundleId: bundleId) {
            return "\(bundleId)|\(title)"
        }
        return bundleId
    }

    private static func loadRememberedOverflow(from defaults: UserDefaults) -> [RememberedOverflowRecord] {
        guard let data = defaults.data(forKey: Keys.rememberedOverflow) else { return [] }
        return (try? JSONDecoder().decode([RememberedOverflowRecord].self, from: data)) ?? []
    }

    private func saveRememberedOverflow() {
        if let data = try? JSONEncoder().encode(rememberedOverflow) {
            UserDefaults.standard.set(data, forKey: Keys.rememberedOverflow)
        }
    }

    /// 余白設定を再読み込みする
    func reloadSpacingValues() {
        let values = SpacingController.readCurrentValues()
        currentSpacing = values.spacing
        currentPadding = values.padding
        if let s = values.spacing {
            draftSpacing = Double(s)
        }
        if let p = values.padding {
            draftPadding = Double(p)
        }
    }

    /// 指定の余白・パディング値を書き込む
    func applySpacing(spacing: Int, padding: Int, label: String? = nil) {
        let ok = SpacingController.apply(spacing: spacing, padding: padding)
        reloadSpacingValues()
        if ok {
            let prefix = label.map { "「\($0)」" } ?? "余白設定"
            statusMessage = "\(prefix)（間隔 \(spacing) / 余白 \(padding)）を保存しました。全アプリへ反映するには一度ログアウト→再ログインしてください。"
        } else {
            statusMessage = "設定の書き込みに失敗しました。"
        }
    }

    /// 余白設定を macOS 標準に戻す
    func resetSpacingToDefault() {
        let ok = SpacingController.resetToSystemDefault()
        reloadSpacingValues()
        draftSpacing = 16
        draftPadding = 16
        if ok {
            statusMessage = "macOS標準の余白設定に戻しました。完全反映には一度ログアウト→再ログインしてください。"
        } else {
            statusMessage = "標準設定へのリセットを確認できませんでした。"
        }
    }

    /// ControlCenter を再起動して一部アイコンの再描画を試みる
    func restartControlCenter() {
        SpacingController.restartControlCenter()
        statusMessage = "ControlCenterを再描画しました（他アプリも含めた完全反映には再ログインが必要です）。"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshNow()
        }
    }

    /// ファイル選択パネルでピン留めするアプリを追加する
    func addPinnedAppWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "バーに常設追加するアプリを選択"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            let path = url.path
            if !pinnedAppPaths.contains(path) {
                pinnedAppPaths.append(path)
            }
        }
    }

    /// ピン留めアプリを削除する
    func removePinnedApp(at path: String) {
        pinnedAppPaths.removeAll { $0 == path }
    }

    /// ピン留めアプリを起動・前面化する
    func launchPinnedApp(at path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    private func updateClockText() {
        guard showClockInSecondBar else { return }
        currentTimeText = Self.clockFormatter.string(from: Date())
    }

    private func startMonitoring() {
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let activateToken = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshMenuEdgeOnly()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    self?.refreshMenuEdgeOnly()
                }
            }
        }
        let launchToken = wsCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
        let terminateToken = wsCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
        let screenToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }

        observers = [activateToken, launchToken, terminateToken, screenToken]
    }
}
