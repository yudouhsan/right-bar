import Foundation

/// メニューバーアイコンの間隔（NSStatusItemSpacing）および選択余白（NSStatusItemSelectionPadding）を管理するコントローラー
enum SpacingController {
    private static let spacingKey = "NSStatusItemSpacing"
    private static let paddingKey = "NSStatusItemSelectionPadding"

    /// 現在のシステム設定値（未設定の場合は nil）を読み取る
    static func readCurrentValues() -> (spacing: Int?, padding: Int?) {
        let spacing = readInt(forKey: spacingKey)
        let padding = readInt(forKey: paddingKey)
        return (spacing, padding)
    }

    /// 間隔・選択余白を書き込む
    @discardableResult
    static func apply(spacing: Int, padding: Int) -> Bool {
        let clampedSpacing = max(1, min(30, spacing))
        let clampedPadding = max(1, min(30, padding))

        let r1 = runCommand("/usr/bin/defaults", arguments: [
            "-currentHost", "write", "-globalDomain", spacingKey, "-int", "\(clampedSpacing)"
        ])
        let r2 = runCommand("/usr/bin/defaults", arguments: [
            "-currentHost", "write", "-globalDomain", paddingKey, "-int", "\(clampedPadding)"
        ])
        return r1.status == 0 && r2.status == 0
    }

    /// カスタム設定を削除して macOS 標準に戻す
    @discardableResult
    static func resetToSystemDefault() -> Bool {
        _ = runCommand("/usr/bin/defaults", arguments: [
            "-currentHost", "delete", "-globalDomain", spacingKey
        ])
        _ = runCommand("/usr/bin/defaults", arguments: [
            "-currentHost", "delete", "-globalDomain", paddingKey
        ])
        let current = readCurrentValues()
        return current.spacing == nil && current.padding == nil
    }

    /// 一部のシステムアイコンの再描画を促すため ControlCenter を再起動する
    static func restartControlCenter() {
        _ = runCommand("/usr/bin/killall", arguments: ["ControlCenter"])
    }

    private static func readInt(forKey key: String) -> Int? {
        let result = runCommand("/usr/bin/defaults", arguments: [
            "-currentHost", "read", "-globalDomain", key
        ])
        guard result.status == 0 else { return nil }
        let trimmed = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return Int(trimmed)
    }

    private static func runCommand(_ executablePath: String, arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            return (process.terminationStatus, output)
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}
