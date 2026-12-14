import AppKit
import SwiftUI

/// 設定画面の3つのメインタブ
private enum SettingsTab: String, CaseIterable, Identifiable {
    case display = "display"
    case reorder = "reorder"
    case appearance = "appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .display: return "表示・画面"
        case .reorder: return "アイコン並び替え"
        case .appearance: return "外観・余白"
        }
    }

    var iconName: String {
        switch self {
        case .display: return "sparkles.rectangle.stack"
        case .reorder: return "arrow.up.arrow.down.square"
        case .appearance: return "slider.horizontal.3"
        }
    }
}

/// モダンな3タブ・Bentoカード・ビジュアル図解を備えた総合設定UI
struct SettingsPopoverView: View {
    @ObservedObject var appState: AppState
    @State private var selectedTab: SettingsTab = .display
    @State private var isAdvancedSpacingExpanded = false
    @Namespace private var tabAnimation

    var body: some View {
        VStack(spacing: 0) {
            headerView
            tabBarView

            Divider()
                .opacity(0.5)

            tabContentView
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
                .opacity(0.5)

            footerView
        }
        .frame(width: 480, height: 580)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - 上部固定ヘッダー

    private var headerView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.accentColor, Color.indigo],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 34, height: 34)
                    Image(systemName: "menubar.dock.rectangle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("RightBar")
                        .font(.system(size: 15, weight: .bold))
                    Text("ノッチ対応・折りたたまないメニューバー")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                statusPill
            }

            if !appState.isAXTrusted {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("アクセシビリティ権限が必要です")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("許可するとメニューバー項目の取得・並び替え・クリック中継が動きます")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("許可する") {
                        MenuBarScanner.requestTrustPrompt()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button("設定") {
                        MenuBarScanner.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.75)
                        )
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var statusPill: some View {
        let info = statusPillInfo
        return HStack(spacing: 5) {
            Circle()
                .fill(info.color)
                .frame(width: 6, height: 6)
            Text(info.text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(info.color)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(info.color.opacity(0.14))
        )
    }

    private var statusPillInfo: (text: String, color: Color) {
        if !appState.isSecondBarEnabled {
            return ("バーOFF", .secondary)
        }
        if appState.shouldShowBarNow {
            if appState.metrics.hasExternalDisplayConnected && appState.activationMode == .allDisplays {
                return ("全画面で稼働中", .green)
            }
            return ("ノートPC画面で稼働中", .green)
        }
        if appState.metrics.hasExternalDisplayConnected {
            return ("外部モニター接続中・自動オフ", .blue)
        }
        return ("待機中", .secondary)
    }

    // MARK: - カプセル型3タブバー

    private var tabBarView: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "ActiveSettingsTab", in: tabAnimation)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    // MARK: - タブコンテンツ分岐

    @ViewBuilder
    private var tabContentView: some View {
        switch selectedTab {
        case .display:
            displayTab
        case .reorder:
            reorderTab
        case .appearance:
            appearanceTab
        }
    }

    // MARK: - タブ1: 表示・画面

    private var displayTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                notchVisualPreviewCard

                bentoCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("常設メニューバー一覧")
                                .font(.system(size: 13, weight: .semibold))
                            Text("他のアプリを操作しても自動で折りたたまれません")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $appState.isSecondBarEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader(title: "起動・表示するディスプレイ", subtitle: "接続環境に応じた自動オン/オフ")

                    VStack(spacing: 7) {
                        ForEach(DisplayActivationMode.allCases) { mode in
                            let isSelected = appState.activationMode == mode
                            Button {
                                appState.activationMode = mode
                            } label: {
                                HStack(spacing: 10) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                            .frame(width: 30, height: 30)
                                        Image(systemName: mode.iconName)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mode.title)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                        Text(mode.subtitle)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 15))
                                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.035))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(
                                                    isSelected ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.08),
                                                    lineWidth: isSelected ? 1.2 : 0.75
                                                )
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    sectionHeader(title: "左側バーに並べる項目", subtitle: "右側のメニューバーに入りきらなかった分を優先配置")

                    HStack(spacing: 8) {
                        ForEach(ItemFilterMode.allCases) { mode in
                            let isSelected = appState.filterMode == mode
                            Button {
                                appState.filterMode = mode
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(mode.title)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 13))
                                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                                    }
                                    Text(mode.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(0.035))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(
                                                    isSelected ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.08),
                                                    lineWidth: isSelected ? 1.2 : 0.75
                                                )
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    /// MacBook 上部ノッチ周辺の配置イメージを図解で表示するカード
    private var notchVisualPreviewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("レイアウトイメージ")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(
                    appState.metrics.hasNotch
                        ? "ノッチ \(Int(appState.metrics.notchWidth))pt / 右側 \(Int(appState.metrics.rightAvailableWidth))pt"
                        : "\(appState.metrics.displayName) (\(Int(appState.metrics.screenWidth))pt)"
                )
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            }

            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.16), Color(white: 0.22)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 44)

                HStack(spacing: 6) {
                    // 左側アプリメニュー
                    HStack(spacing: 5) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 9))
                        Text("アプリ  ファイル  編集")
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.leading, 8)

                    // 左メニューとの間隔
                    Spacer(minLength: 4)

                    // RightBar ピル表現
                    HStack(spacing: 3) {
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: 2, height: 11)
                        let previewSlice = Array(appState.displayedStatusItems.prefix(4))
                        if previewSlice.isEmpty {
                            ForEach(0..<3, id: \.self) { _ in
                                Circle()
                                    .fill(Color.white.opacity(0.35))
                                    .frame(width: 8, height: 8)
                            }
                        } else {
                            ForEach(previewSlice) { item in
                                StatusItemIconView(
                                    image: item.appIcon,
                                    symbolName: item.symbolName,
                                    shortText: item.shortText,
                                    iconSize: 11,
                                    symbolSize: 9
                                )
                                .foregroundStyle(.white)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(appState.shouldShowBarNow ? 0.18 : 0.06))
                    )
                    .opacity(appState.shouldShowBarNow ? 1.0 : 0.4)

                    // 中央ノッチシルエット
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 6,
                        bottomTrailingRadius: 6,
                        topTrailingRadius: 0
                    )
                    .fill(Color.black)
                    .frame(width: 56, height: 22)
                    .offset(y: -7)

                    // 右側の純正メニューバー表現
                    HStack(spacing: 4) {
                        Image(systemName: "wifi")
                        Image(systemName: "battery.75percent")
                        Text("16:20")
                    }
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.trailing, 8)
                }
                .frame(height: 36)
                .padding(.top, 4)

                if !appState.shouldShowBarNow && appState.isSecondBarEnabled {
                    Text("外部モニター接続中のため自動オフ中（ノートPC単体時に表示）")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.blue.opacity(0.85)))
                        .offset(y: 24)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(12)
        .background(bentoCardBackground)
    }

    // MARK: - タブ2: アイコン並び替え

    private var reorderTab: some View {
        VStack(spacing: 10) {
            // ライブプレビューバー
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("バーの並び順ライブプレビュー", systemImage: "eye")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("左から右の順に表示")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        let items = appState.displayedStatusItems
                        if items.isEmpty {
                            Text("表示対象アイコンなし（下のリストで設定・記憶できます）")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        } else {
                            ForEach(items) { item in
                                StatusItemIconView(
                                    image: item.appIcon,
                                    symbolName: item.symbolName,
                                    shortText: item.shortText,
                                    iconSize: 15,
                                    symbolSize: 12
                                )
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                                .help(item.appName)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .frame(height: 30)
                .frame(maxWidth: .infinity)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .padding(10)
            .background(bentoCardBackground)
            .padding(.horizontal, 16)
            .padding(.top, 12)

            // ツールバー行
            HStack(spacing: 8) {
                Text("検出中のアイコン（ドラッグまたは↑↓で並び替え）")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    appState.addPinnedAppWithPanel()
                } label: {
                    Label("追加", systemImage: "plus")
                }
                .controlSize(.small)

                Button("順序リセット") {
                    appState.resetItemOrder()
                }
                .controlSize(.small)
                .disabled(appState.manageableItems.isEmpty)
            }
            .padding(.horizontal, 16)

            // ピン留めアプリがある場合のみコンパクトチップ表示
            if !appState.pinnedApps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("ピン留め:")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        ForEach(appState.pinnedApps) { app in
                            HStack(spacing: 4) {
                                if let icon = app.icon {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .frame(width: 13, height: 13)
                                }
                                Text(app.name)
                                    .font(.system(size: 10.5))
                                Button {
                                    appState.removePinnedApp(at: app.path)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }

            // ドラッグ＆ドロップ並び替えリスト
            let items = appState.manageableItems
            if items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: appState.isAXTrusted ? "menubar.rectangle" : "lock.shield")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    Text(
                        appState.isAXTrusted
                            ? "メニューバー項目が検出されていません。「再スキャン」を押してください。"
                            : "上の「許可する」ボタンからアクセシビリティ権限を許可すると、アイコンを並び替えできます。"
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let key = appState.itemOrderKey(for: item)
                        let isHidden = appState.isItemHidden(key: key)

                        HStack(spacing: 8) {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)

                            StatusItemIconView(
                                image: item.appIcon,
                                symbolName: item.symbolName,
                                shortText: item.shortText,
                                iconSize: 18,
                                symbolSize: 13
                            )
                            .frame(width: 22, height: 22)
                            .opacity(isHidden ? 0.38 : 1.0)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.appName)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(isHidden ? .secondary : .primary)
                                    .lineLimit(1)
                                if !item.title.isEmpty && item.title != item.appName {
                                    Text(item.title)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            // 状態ピル
                            let badge = itemStatusBadge(item: item, isHidden: isHidden)
                            Text(badge.text)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(badge.color)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(badge.color.opacity(0.14)))

                            // 上下移動ボタン
                            HStack(spacing: 2) {
                                Button {
                                    appState.moveItemStep(key: key, offset: -1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 18, height: 18)
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == 0)

                                Button {
                                    appState.moveItemStep(key: key, offset: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .frame(width: 18, height: 18)
                                }
                                .buttonStyle(.borderless)
                                .disabled(index == items.count - 1)
                            }

                            // 表示／非表示トグル
                            Button {
                                appState.toggleItemHidden(key: key)
                            } label: {
                                Image(systemName: isHidden ? "eye.slash" : "eye.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(isHidden ? Color.secondary : Color.accentColor)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.borderless)
                            .help(isHidden ? "左側バーに表示する" : "左側バーから隠す")
                        }
                        .padding(.vertical, 2)
                    }
                    .onMove { source, destination in
                        appState.moveManageableItems(from: source, to: destination)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.03))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                        )
                )
                .padding(.horizontal, 16)
            }

            // 純正メニューバー側の並び替え案内
            HStack(spacing: 10) {
                Image(systemName: "command.square.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(Color.accentColor)
                Text("ノッチ右側の純正アイコンを入れ替えるには、⌘ Command キーを押しながら直接ドラッグしてください。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("システム設定") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            .padding(10)
            .background(bentoCardBackground)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private func itemStatusBadge(item: DetectedStatusItem, isHidden: Bool) -> (text: String, color: Color) {
        if isHidden {
            return ("非表示", .secondary)
        }
        if item.isOverflowingNotch {
            return ("左バー対象", .orange)
        }
        return ("右側表示中", .green)
    }

    // MARK: - タブ3: 外観・余白スリム化

    private var appearanceTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Bentoカード1: 左側バーの外観微調整
                bentoCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("バーの位置とデザイン", systemImage: "paintbrush.pointed")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Picker("", selection: $appState.placementMode) {
                                ForEach(BarPlacementMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .frame(width: 190)
                        }

                        if appState.placementMode == .inMenuBarLeftOfNotch {
                            sliderRow(
                                label: "左メニューとの間隔",
                                valueText: "\(Int(appState.leftMenuGap))pt",
                                value: $appState.leftMenuGap,
                                range: 8...64,
                                step: 1
                            )
                            Text("検出中の左メニュー右端: \(Int(appState.frontMenuRightX))pt")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(.secondary)
                        } else {
                            sliderRow(
                                label: "右端マージン",
                                valueText: "\(Int(appState.rightMargin))pt",
                                value: $appState.rightMargin,
                                range: 0...40,
                                step: 1
                            )
                        }

                        sliderRow(
                            label: "バーの高さ",
                            valueText: "\(Int(appState.barHeight))pt",
                            value: $appState.barHeight,
                            range: 22...36,
                            step: 1
                        )

                        sliderRow(
                            label: "背景の不透明度",
                            valueText: "\(Int(appState.barOpacity * 100))%",
                            value: $appState.barOpacity,
                            range: 0.5...1.0,
                            step: 0.02
                        )

                        Divider().opacity(0.4)

                        Toggle("バー右端にコンパクト時計を表示", isOn: $appState.showClockInSecondBar)
                            .font(.system(size: 12))

                        HStack {
                            Text("記憶したはみ出し項目: \(appState.rememberedOverflow.count)件")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("はみ出し記憶をリセット") {
                                appState.clearRememberedOverflow()
                            }
                            .controlSize(.small)
                            .disabled(appState.rememberedOverflow.isEmpty)
                        }
                    }
                }

                // Bentoカード2: 純正メニューバーの余白スリム化
                bentoCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("純正メニューバーの余白スリム化", systemImage: "arrow.left.and.right.square")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Text(currentSpacingBadge)
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                                .foregroundStyle(Color.accentColor)
                        }

                        Text("ノッチ右側の間隔自体を詰めて、1列に収まるアイコン数を増やします。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            presetTile(title: "標準に戻す", subtitle: "macOS デフォルト", isPrimary: false) {
                                appState.resetSpacingToDefault()
                            }
                            presetTile(title: "ややスリム", subtitle: "間隔 10pt / 余白 8pt", isPrimary: false) {
                                appState.applySpacing(spacing: 10, padding: 8, label: "ややスリム")
                            }
                            presetTile(title: "コンパクト推奨", subtitle: "間隔 6pt / 余白 6pt", isPrimary: true) {
                                appState.applySpacing(spacing: 6, padding: 6, label: "コンパクト推奨")
                            }
                            presetTile(title: "超高密度", subtitle: "間隔 4pt / 余白 4pt", isPrimary: false) {
                                appState.applySpacing(spacing: 4, padding: 4, label: "超高密度")
                            }
                        }

                        DisclosureGroup("詳細な数値調整・再描画", isExpanded: $isAdvancedSpacingExpanded) {
                            VStack(alignment: .leading, spacing: 8) {
                                sliderRow(
                                    label: "アイコン間隔",
                                    valueText: "\(Int(appState.draftSpacing))pt",
                                    value: $appState.draftSpacing,
                                    range: 2...20,
                                    step: 1
                                )
                                sliderRow(
                                    label: "選択余白",
                                    valueText: "\(Int(appState.draftPadding))pt",
                                    value: $appState.draftPadding,
                                    range: 2...20,
                                    step: 1
                                )

                                HStack {
                                    Button("この値を適用") {
                                        appState.applySpacing(
                                            spacing: Int(appState.draftSpacing),
                                            padding: Int(appState.draftPadding),
                                            label: "カスタム設定"
                                        )
                                    }
                                    .controlSize(.small)

                                    Spacer()

                                    Button("ControlCenterを再描画") {
                                        appState.restartControlCenter()
                                    }
                                    .controlSize(.small)
                                }

                                Text("※ 全アプリへの完全反映には一度ログアウト→再ログインが必要です。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 8)
                        }
                        .font(.system(size: 11.5, weight: .medium))

                        if let message = appState.statusMessage {
                            Text(message)
                                .font(.system(size: 10.5))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.12))
                                )
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - 下部固定フッター

    private var footerView: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: appState.metrics.isBuiltInDisplay ? "laptopcomputer" : "display")
                    .font(.system(size: 11))
                Text(appState.metrics.displayName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.primary.opacity(0.06)))

            Button("再スキャン") {
                appState.refreshNow()
            }
            .controlSize(.small)

            Spacer()

            Button("RightBar を終了") {
                NSApplication.shared.terminate(nil)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - 共通パーツ

    private var currentSpacingBadge: String {
        if let s = appState.currentSpacing, let p = appState.currentPadding {
            return "現在: \(s)/\(p)"
        }
        return "macOS標準"
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }

    private func sliderRow(
        label: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .frame(width: 110, alignment: .leading)
            Slider(value: value, in: range, step: step)
            Text(valueText)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
    }

    private func presetTile(
        title: String,
        subtitle: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isPrimary ? Color.accentColor : .primary)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isPrimary ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                isPrimary ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08),
                                lineWidth: 0.75
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func bentoCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .background(bentoCardBackground)
    }

    private var bentoCardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.primary.opacity(0.035))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            }
    }
}
