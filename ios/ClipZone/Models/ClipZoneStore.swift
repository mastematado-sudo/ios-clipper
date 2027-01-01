import Foundation
import ReplayKit
import Photos
import SwiftUI
import UIKit
import UserNotifications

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
    @Published var activeGameIndex: Int = 0 { didSet { syncToSharedDefaults() } }
    @Published var captureGameAudio: Bool = true { didSet { syncToSharedDefaults() } }
    @Published var captureMicAudio: Bool = false { didSet { syncToSharedDefaults() } }
    @Published var volumeDoubleTapEnabled: Bool = true
    @Published var acceptVolumeDownToo: Bool = false
    @Published var isRecordingScreen: Bool = false
    @Published var isBroadcastRunning: Bool = false
    @Published var hasBroadcastExtension: Bool = false

    private let volumeMonitor = VolumeDoubleTapMonitor()
    private var broadcastPollTimer: Timer?

    // Aba Imagem (Realce Vermelho + Qualidade)
    @Published var colorPreset: String = "capa"
    @Published var saturation: Double = 1.65
    @Published var brightness: Double = 0.08
    @Published var contrast: Double = 1.22
    @Published var warmth: Double = 4
    @Published var codec: String = "HEVC" { didSet { syncToSharedDefaults() } }
    @Published var bitrateMbps: Int = 10 { didSet { syncToSharedDefaults() } }
    @Published var hardwareAccel: Bool = true
    @Published var zeroLagBuffer: Bool = true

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
        hasBroadcastExtension = Self.detectBroadcastExtension()
        syncToSharedDefaults()
        volumeMonitor.acceptVolumeDownToo = acceptVolumeDownToo
        volumeMonitor.onDoubleVolumeUp = { [weak self] in
            self?.triggerInstantClipFromExternal(sourceLabel: "2x Volume")
        }
        if volumeDoubleTapEnabled {
            volumeMonitor.start(keepAliveInBackground: true)
        }
        refreshBroadcastStatus()
        broadcastPollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.refreshBroadcastStatus()
        }
    }

    deinit {
        broadcastPollTimer?.invalidate()
    }

    private static func detectBroadcastExtension() -> Bool {
        guard let plugInsURL = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: plugInsURL, includingPropertiesForKeys: nil) else {
            return false
        }
        return items.contains { $0.pathExtension == "appex" }
    }

    func refreshBroadcastStatus() {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else {
            isBroadcastRunning = false
            return
        }
        defaults.synchronize()
        let active = defaults.bool(forKey: "isBroadcastActive")
        let heartbeat = defaults.double(forKey: "broadcastHeartbeat")
        let fresh = (Date().timeIntervalSince1970 - heartbeat) < 6.0
        let running = active && fresh
        if isBroadcastRunning != running {
            DispatchQueue.main.async {
                self.isBroadcastRunning = running
            }
        }
    }

    func showToast(_ message: String) {
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.2)) {
                self.toastMessage = message
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                if self.toastMessage == message {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.toastMessage = nil
                    }
                }
            }
        }
    }

    func syncToSharedDefaults() {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else { return }
        let g = activeGame
        defaults.set(g.clipDuration, forKey: "clipDuration")
        defaults.set(g.resolution, forKey: "clipResolution")
        defaults.set(g.fps, forKey: "clipFPS")
        defaults.set(captureGameAudio, forKey: "captureGameAudio")
        defaults.set(captureMicAudio || g.includeMic, forKey: "captureMicAudio")
        defaults.set(codec, forKey: "clipCodec")
        defaults.set(bitrateMbps, forKey: "clipBitrateMbps")
    }

    func setVolumeDoubleTap(enabled: Bool) {
        volumeDoubleTapEnabled = enabled
        if enabled {
            volumeMonitor.acceptVolumeDownToo = acceptVolumeDownToo
            volumeMonitor.start(keepAliveInBackground: true)
            showToast("✓ 2x Volume ativado!")
        } else {
            volumeMonitor.stop()
            BackgroundAudioKeepAlive.shared.stop()
            showToast("2x Volume desativado.")
        }
    }

    func setAcceptVolumeDownToo(enabled: Bool) {
        acceptVolumeDownToo = enabled
        volumeMonitor.acceptVolumeDownToo = enabled
        if volumeDoubleTapEnabled {
            showToast(enabled ? "✓ Agora aceita Volume + ou - (2x)!" : "Agora só Aumentar Volume (+) 2x.")
        }
    }

    func toggleRealScreenRecording() {
        let recorder = RPScreenRecorder.shared()
        if recorder.isRecording {
            let outputURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("iosclipper_\(Int(Date().timeIntervalSince1970)).mp4")
            recorder.stopRecording(withOutput: outputURL) { [weak self] error in
                DispatchQueue.main.async {
                    self?.isRecordingScreen = false
                }
                if let error = error {
                    self?.showToast("Erro ao salvar: \(error.localizedDescription)")
                    return
                }
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    guard status == .authorized || status == .limited else {
                        self?.showToast("Permita acesso às Fotos para salvar!")
                        return
                    }
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
                    }) { success, _ in
                        if success {
                            self?.recordClipMetadata()
                            self?.showToast("✓ Vídeo salvo na Galeria (Fotos)!")
                        } else {
                            self?.showToast("Falha ao salvar na Galeria.")
                        }
                    }
                }
            }
        } else {
            guard recorder.isAvailable else {
                showToast("Gravador indisponível neste dispositivo.")
                return
            }
            recorder.isMicrophoneEnabled = captureMicAudio || activeGame.includeMic
            recorder.startRecording { [weak self] error in
                DispatchQueue.main.async {
                    if let error = error {
                        self?.showToast("Erro ao iniciar: \(error.localizedDescription)")
                    } else {
                        self?.isRecordingScreen = true
                        self?.showToast("● Gravando tela! Toque de novo p/ salvar.")
                    }
                }
            }
        }
    }

    func saveInstantClip() {
        // Sinaliza imediatamente a extensão ReplayKit via App Group (UserDefaults + arquivo)
        // e Darwin Notification para exportar e salvar na Galeria sem precisar abrir o app.
        let now = Date().timeIntervalSince1970
        if let defaults = UserDefaults(suiteName: Self.appGroupID) {
            defaults.set(now, forKey: "saveClipRequestedAt")
            defaults.synchronize()
        }
        if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupID) {
            let triggerFile = container.appendingPathComponent("clip_trigger.txt")
            try? "\(now)".write(to: triggerFile, atomically: true, encoding: .utf8)
        }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName("com.clipzone.saveClip" as CFString), nil, nil, true)

        recordClipMetadata()
        let g = activeGame
        showToast("● Últimos \(g.clipDuration)s salvos (continua gravando)!")
    }

    func triggerInstantClipFromExternal(sourceLabel: String) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        saveInstantClip()

        if UIApplication.shared.applicationState != .active {
            let content = UNMutableNotificationContent()
            content.title = "ClipZone (\(sourceLabel))"
            content.body = "Clipe de \(activeGame.clipDuration)s solicitado! Exportando em segundo plano..."
            let req = UNNotificationRequest(
                identifier: "clip_trigger_\(Int(Date().timeIntervalSince1970))",
                content: content,
                trigger: nil
            )
            UNUserNotificationCenter.current().add(req)
        }
    }

    private func recordClipMetadata() {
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
        DispatchQueue.main.async {
            self.clips.insert(item, at: 0)
        }
    }
}
