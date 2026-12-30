import AppIntents
import Foundation

struct SaveClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Salvar Clipe (ClipZone)"
    static var description = IntentDescription("Salva imediatamente os últimos segundos do buffer retroativo do ClipZone.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let groupID = "group.com.clipzone.shared"
        let now = Date().timeIntervalSince1970
        let defaults = UserDefaults(suiteName: groupID)
        let sec = defaults?.integer(forKey: "clipDuration") ?? 30
        defaults?.set(now, forKey: "saveClipRequestedAt")
        defaults?.synchronize()
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
            let triggerFile = container.appendingPathComponent("clip_trigger.txt")
            try? "\(now)".write(to: triggerFile, atomically: true, encoding: .utf8)
        }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName("com.clipzone.saveClip" as CFString), nil, nil, true)
        return .result(dialog: "Salvando os últimos \(sec > 0 ? sec : 30) segundos na Galeria!")
    }
}

struct ClipZoneShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveClipIntent(),
            phrases: ["Salvar clipe no \(.applicationName)", "Clipar no \(.applicationName)"],
            shortTitle: "Salvar Clipe",
            systemImageName: "record.circle"
        )
    }
}
