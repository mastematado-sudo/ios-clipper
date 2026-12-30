import Foundation
import Combine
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
    @Published var activeGameIndex: Int = 0
    @Published var captureGameAudio: Bool = true
    @Published var captureMicAudio: Bool = false
    @Published var showFloatingBubble: Bool = true
    @Published var hidePanelInClip: Bool = true
    @Published var hudSnap: Bool = true
    @Published var hudSize: CGFloat = 200
    @Published var hudOpacity: Double = 0.96
    @Published var pipAutoStartEnabled: Bool = true
    @Published var volumeDoubleTapEnabled: Bool = true
    @Published var isRecordingScreen: Bool = false

    let pipService = FloatingPiPService()
    private let volumeMonitor = VolumeDoubleTapMonitor()
    private var cancellables = Set<AnyCancellable>()

    // Aba Imagem (Realce Vermelho + Qualidade)
    @Published var colorPreset: String = "capa"
    @Published var saturation: Double = 1.65
    @Published var brightness: Double = 0.08
    @Published var contrast: Double = 1.22
    @Published var warmth: Double = 4
    @Published var codec: String = "HEVC"
    @Published var bitrateMbps: Int = 12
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
        syncToSharedDefaults()
        pipService.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
        pipService.onClipTriggered = { [weak self] in
            self?.triggerInstantClipFromExternal(sourceLabel: "Painel Flutuante")
        }
        volumeMonitor.onDoubleVolumeUp = { [weak self] in
            self?.triggerInstantClipFromExternal(sourceLabel: "2x Volume +")
        }
        pipService.updateDuration(activeGame.clipDuration)
        if pipAutoStartEnabled {
            pipService.prepareForBackgroundAutoPiP()
        }
        if volumeDoubleTapEnabled {
            volumeMonitor.start(keepAliveInBackground: true)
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
        defaults.set(hidePanelInClip, forKey: "hidePanelInClip")
        defaults.set(codec, forKey: "clipCodec")
        defaults.set(bitrateMbps, forKey: "clipBitrateMbps")
        pipService.updateDuration(g.clipDuration)
    }

    func setVolumeDoubleTap(enabled: Bool) {
        volumeDoubleTapEnabled = enabled
        if enabled {
            volumeMonitor.start(keepAliveInBackground: true)
            showToast("✓ 2x Aumentar Volume (+) ativado!")
        } else {
            volumeMonitor.stop()
            if !pipAutoStartEnabled && !pipService.isActive {
                BackgroundAudioKeepAlive.shared.stop()
            }
            showToast("2x Aumentar Volume (+) desativado.")
        }
    }

    func setPiPAutoStart(enabled: Bool) {
        pipAutoStartEnabled = enabled
        pipService.updateAutoStart(enabled)
        if enabled {
            pipService.prepareForBackgroundAutoPiP()
        } else if !volumeDoubleTapEnabled && !pipService.isActive {
            BackgroundAudioKeepAlive.shared.stop()
        }
    }

    func toggleFloatingOverlayAcrossApps() {
        if pipService.isActive {
            pipService.stopPiP()
            showToast("Painel flutuante fora do app fechado.")
        } else if pipService.isSupported {
            pipService.startPiP()
            showToast("✓ Painel flutuante ativo! Pode abrir o jogo.")
        } else {
            showToast("Picture-in-Picture não suportado neste aparelho.")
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
        // Apenas sinaliza o timestamp para a extensão ReplayKit exportar os últimos N segundos
        // SEM parar a gravação contínua em segundo plano!
        if let defaults = UserDefaults(suiteName: Self.appGroupID) {
            defaults.set(Date().timeIntervalSince1970, forKey: "saveClipRequestedAt")
        }
        recordClipMetadata()
        pipService.flashSavedStatus()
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
