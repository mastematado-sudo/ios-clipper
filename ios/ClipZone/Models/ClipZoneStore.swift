import Foundation

struct GameProfile: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var resolution: String   // 720p, 1080p, 1440p
    var fps: Int             // 30, 60, 120
    var boosterLevel: String // leve, equilibrado, turbo
    var clipDuration: Int    // 15, 30, 45, 60, 120
    var stretchedExport: Bool
    var includeMic: Bool
}

struct ClipItem: Identifiable, Codable {
    let id: UUID
    let title: String
    let duration: Int
    let resolution: String
    let fps: Int
    let audioLabel: String
    let stretched: Bool
    let createdAt: Date
}

struct ProtectedApp: Identifiable, Codable {
    let id: String
    let name: String
    let detail: String
    var isProtected: Bool
}

final class ClipZoneStore: ObservableObject {
    static let appGroupID = "group.com.clipzone.shared"

    @Published var games: [GameProfile] = [
        GameProfile(id: UUID(), name: "Free Fire MAX", resolution: "1080p", fps: 60, boosterLevel: "equilibrado", clipDuration: 30, stretchedExport: false, includeMic: false),
        GameProfile(id: UUID(), name: "Free Fire", resolution: "720p", fps: 60, boosterLevel: "turbo", clipDuration: 30, stretchedExport: false, includeMic: false),
        GameProfile(id: UUID(), name: "COD Mobile", resolution: "1080p", fps: 60, boosterLevel: "equilibrado", clipDuration: 45, stretchedExport: false, includeMic: true),
        GameProfile(id: UUID(), name: "Standoff 2", resolution: "1080p", fps: 120, boosterLevel: "turbo", clipDuration: 30, stretchedExport: true, includeMic: false)
    ]
    @Published var activeGameIndex: Int = 0
    @Published var captureGameAudio: Bool = true
    @Published var captureMicAudio: Bool = false
    @Published var showFloatingBubble: Bool = true
    @Published var hidePanelInClip: Bool = true
    @Published var hudSnap: Bool = true
    @Published var hudSize: CGFloat = 58
    @Published var hudOpacity: Double = 0.92
    @Published var clips: [ClipItem] = []
    @Published var protectedApps: [ProtectedApp] = [
        ProtectedApp(id: "wa", name: "WhatsApp", detail: "Manter notificações/áudio", isProtected: true),
        ProtectedApp(id: "sp", name: "Spotify", detail: "Não cortar música", isProtected: true),
        ProtectedApp(id: "dc", name: "Discord", detail: "Proteger call durante o jogo", isProtected: false)
    ]
    @Published var toastMessage: String?

    var activeGame: GameProfile {
        get { games[min(activeGameIndex, max(0, games.count - 1))] }
        set {
            games[min(activeGameIndex, max(0, games.count - 1))] = newValue
            syncToSharedDefaults()
        }
    }

    init() {
        syncToSharedDefaults()
    }

    func syncToSharedDefaults() {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else { return }
        let g = activeGame
        defaults.set(g.clipDuration, forKey: "clipDuration")
        defaults.set(g.resolution, forKey: "clipResolution")
        defaults.set(g.fps, forKey: "clipFPS")
        defaults.set(captureGameAudio, forKey: "captureGameAudio")
        defaults.set(captureMicAudio || g.includeMic, forKey: "captureMicAudio")
        defaults.set(hidePanelInClip, forKey: "hidePanelInClip")
    }

    func saveInstantClip() {
        if let defaults = UserDefaults(suiteName: Self.appGroupID) {
            defaults.set(Date().timeIntervalSince1970, forKey: "saveClipRequestedAt")
        }
        let g = activeGame
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss"
        let item = ClipItem(
            id: UUID(),
            title: "\(g.name) \(fmt.string(from: Date()))",
            duration: g.clipDuration,
            resolution: g.resolution,
            fps: g.fps,
            audioLabel: (captureMicAudio || g.includeMic) ? "Jogo + Mic" : (captureGameAudio ? "Só Jogo" : "Mudo"),
            stretched: g.stretchedExport,
            createdAt: Date()
        )
        clips.insert(item, at: 0)
        toastMessage = "● Últimos \(g.clipDuration)s salvos!"
    }
}
