import AppIntents
import Foundation

struct SaveClipIntent: AppIntent {
    static var title: LocalizedStringResource = "Salvar Clipe (ClipZone)"
    static var description = IntentDescription("Salva imediatamente os últimos segundos do buffer retroativo do ClipZone.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let defaults = UserDefaults(suiteName: "group.com.clipzone.shared")
        let sec = defaults?.integer(forKey: "clipDuration") ?? 30
        defaults?.set(Date().timeIntervalSince1970, forKey: "saveClipRequestedAt")
        return .result(dialog: "Salvando os últimos \(sec > 0 ? sec : 30) segundos no ClipZone!")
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
