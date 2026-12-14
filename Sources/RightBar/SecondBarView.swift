import AppKit
import SwiftUI

/// アプリアイコン・SF Symbol・短縮文字を統一的に描画する共通アイコンビュー
struct StatusItemIconView: View {
    let image: NSImage?
    let symbolName: String?
    let shortText: String?
    var fallbackSystemName: String = "app.dashed"
    var iconSize: CGFloat = 16
    var symbolSize: CGFloat = 13

    var body: some View {
        Group {
            if let shortText {
                Text(shortText)
                    .font(.system(size: max(9, iconSize * 0.62), weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: iconSize, height: max(14, iconSize - 1))
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.14))
                    )
            } else if let symbolName {
                Image(systemName: symbolName)
                    .font(.system(size: symbolSize, weight: .medium))
                    .foregroundStyle(.primary)
            } else if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: iconSize, height: iconSize)
            } else {
                Image(systemName: fallbackSystemName)
                    .font(.system(size: symbolSize, weight: .medium))
                    .foregroundStyle(.primary)
            }
        }
    }
}

/// メニューバー内（ノッチ左側）またはメニューバー直下に常時表示される、折りたたまない一覧バーのUI
struct SecondBarView: View {
    @ObservedObject var appState: AppState
    let onOpenSettings: () -> Void

    private var isInMenuBar: Bool {
        appState.placementMode == .inMenuBarLeftOfNotch
    }

    /// ノッチ画面の1段目モード時のみ、左メニュー手前〜ノッチ左端の全幅を使う
    private var isFullLeftSpanInNotchBar: Bool {
        isInMenuBar && appState.metrics.hasNotch
    }

    private var effectiveBarHeight: CGFloat {
        if isInMenuBar {
            let maxHeight = max(22.0, appState.metrics.menuBarHeight - 6.0)
            return min(CGFloat(appState.barHeight), maxHeight)
        }
        return CGFloat(appState.barHeight)
    }

    private var iconButtonSize: CGFloat {
        max(18, effectiveBarHeight - 6)
    }

    var body: some View {
        HStack(spacing: 4) {
            if isInMenuBar {
                // 左側のアプリメニュー（File / Edit 等）と視覚的に区別するための縦アクセントライン
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.38))
                    .frame(width: 2.5, height: max(12, effectiveBarHeight - 12))
                    .padding(.leading, 2)
            }

            if !appState.isAXTrusted {
                Button {
                    MenuBarScanner.requestTrustPrompt()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        appState.refreshNow()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("アクセシビリティを許可（クリック）")
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
                .help("システム設定で RightBar にアクセシビリティ権限を許可すると、メニューバー項目をここに一覧表示してクリックできます")
                .frame(maxWidth: isFullLeftSpanInNotchBar ? .infinity : nil, alignment: .leading)
            } else {
                mainItemsContent
            }

            if !appState.pinnedApps.isEmpty && !isFullLeftSpanInNotchBar {
                pinnedAppsSection
            }

            if appState.showClockInSecondBar {
                barDivider
                Text(appState.currentTimeText)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 4)
            }

            barDivider

            HStack(spacing: 1.5) {
                HoverIconButton(
                    image: nil,
                    symbolName: "arrow.clockwise",
                    shortText: nil,
                    fallbackSystemName: "arrow.clockwise",
                    showOverflowBadge: false,
                    tooltip: "メニューバー項目を再スキャン",
                    buttonSize: iconButtonSize,
                    symbolSize: 11
                ) {
                    appState.refreshNow()
                }

                HoverIconButton(
                    image: nil,
                    symbolName: "slider.horizontal.3",
                    shortText: nil,
                    fallbackSystemName: "slider.horizontal.3",
                    showOverflowBadge: false,
                    tooltip: "RightBar の設定を開く",
                    buttonSize: iconButtonSize,
                    symbolSize: 11
                ) {
                    onOpenSettings()
                }
            }
        }
        .padding(.horizontal, isInMenuBar ? 6 : 8)
        .frame(maxWidth: isFullLeftSpanInNotchBar ? .infinity : 560)
        .frame(height: effectiveBarHeight)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(appState.barOpacity)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
                }
        }
        .fixedSize(horizontal: !isFullLeftSpanInNotchBar, vertical: true)
    }

    @ViewBuilder
    private var mainItemsContent: some View {
        let items = appState.displayedStatusItems
        if items.isEmpty && (!isFullLeftSpanInNotchBar || appState.pinnedApps.isEmpty) {
            Text(
                appState.filterMode == .overflowOnly
                    ? "右側から溢れた項目がここに入ります（< を1回開くと自動記憶）"
                    : "検出項目なし"
            )
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .frame(maxWidth: isFullLeftSpanInNotchBar ? .infinity : nil, alignment: .trailing)
        } else if isFullLeftSpanInNotchBar {
            // ノッチ左側全幅モード：収まる間は右（ノッチ側）から左へ詰め、溢れたら横スクロール
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 1.5) {
                    Spacer(minLength: 0)
                    statusItemsLoop(items)
                    if !appState.pinnedApps.isEmpty {
                        barDivider
                        pinnedAppsLoop
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 1.5) {
                        statusItemsLoop(items)
                        if !appState.pinnedApps.isEmpty {
                            barDivider
                            pinnedAppsLoop
                        }
                    }
                    .padding(.trailing, 2)
                }
                .defaultScrollAnchor(.trailing)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            // 外部モニター・2段目モード：中身に合ったコンパクト幅（最大幅を超えたら横スクロール）
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 1.5) {
                    statusItemsLoop(items)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 1.5) {
                        statusItemsLoop(items)
                    }
                }
                .defaultScrollAnchor(.trailing)
            }
        }
    }

    private func statusItemsLoop(_ items: [DetectedStatusItem]) -> some View {
        ForEach(items) { item in
            HoverIconButton(
                image: item.appIcon,
                symbolName: item.symbolName,
                shortText: item.shortText,
                fallbackSystemName: "app.dashed",
                showOverflowBadge: appState.filterMode == .allItems && item.isOverflowingNotch,
                tooltip: tooltipText(for: item),
                buttonSize: iconButtonSize
            ) {
                MenuBarScanner.triggerItem(item, metrics: appState.metrics)
            }
        }
    }

    private var pinnedAppsSection: some View {
        HStack(spacing: 1.5) {
            barDivider
            pinnedAppsLoop
        }
    }

    private var pinnedAppsLoop: some View {
        ForEach(appState.pinnedApps) { app in
            HoverIconButton(
                image: app.icon,
                symbolName: nil,
                shortText: nil,
                fallbackSystemName: "app.fill",
                showOverflowBadge: false,
                tooltip: "\(app.name) を開く",
                buttonSize: iconButtonSize
            ) {
                appState.launchPinnedApp(at: app.path)
            }
            .contextMenu {
                Button("バーから外す", role: .destructive) {
                    appState.removePinnedApp(at: app.path)
                }
            }
        }
    }

    private var barDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.16))
            .frame(width: 1, height: max(12, effectiveBarHeight - 12))
            .padding(.horizontal, 1)
    }

    private func tooltipText(for item: DetectedStatusItem) -> String {
        let base = item.title != item.appName && !item.title.isEmpty
            ? "\(item.appName) — \(item.title)"
            : item.appName
        return item.isOverflowingNotch ? "\(base)（ノッチ右側から溢れた項目）" : base
    }
}

/// ホバー時のハイライト・各種アイコン表示を備えたセカンドバー用小型ボタン
private struct HoverIconButton: View {
    let image: NSImage?
    let symbolName: String?
    let shortText: String?
    let fallbackSystemName: String
    let showOverflowBadge: Bool
    let tooltip: String
    let buttonSize: CGFloat
    var symbolSize: CGFloat = 13
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                StatusItemIconView(
                    image: image,
                    symbolName: symbolName,
                    shortText: shortText,
                    fallbackSystemName: fallbackSystemName,
                    iconSize: 16,
                    symbolSize: symbolSize
                )
                .frame(width: buttonSize, height: buttonSize)

                if showOverflowBadge {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 4.5, height: 4.5)
                        .offset(x: -1, y: 1)
                }
            }
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.14 : 0.0))
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(tooltip)
    }
}
