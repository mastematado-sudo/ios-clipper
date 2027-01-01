import Foundation
import AVFoundation
import UIKit

/// Mantém uma sessão de áudio silenciosa ativa em segundo plano (.playback + .mixWithOthers)
/// e se recupera automaticamente de interrupções causadas por jogos (como Free Fire).
final class BackgroundAudioKeepAlive {
    static let shared = BackgroundAudioKeepAlive()

    private var player: AVAudioPlayer?
    private(set) var isRunning = false
    private var shouldBeRunning = false
    private let queue = DispatchQueue(label: "com.clipzone.keepalive")
    private var observersRegistered = false

    private init() {
        registerNotifications()
    }

    func start() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.shouldBeRunning = true
            self.startInternal()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.shouldBeRunning = false
            self.player?.stop()
            self.player = nil
            self.isRunning = false
        }
    }

    private func startInternal() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }

        if let p = player {
            if !p.isPlaying {
                p.play()
            }
            isRunning = p.isPlaying
            return
        }

        guard let wavData = makeSilentWavData(durationSeconds: 2, sampleRate: 8000),
              let audioPlayer = try? AVAudioPlayer(data: wavData) else {
            return
        }
        audioPlayer.numberOfLoops = -1
        audioPlayer.volume = 0.01
        audioPlayer.prepareToPlay()
        if audioPlayer.play() {
            self.player = audioPlayer
            self.isRunning = true
        }
    }

    private func registerNotifications() {
        guard !observersRegistered else { return }
        observersRegistered = true

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            guard let self = self else { return }
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = typeRaw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))

            self.queue.async {
                guard self.shouldBeRunning else { return }
                if type == .ended {
                    self.startInternal()
                } else if type == .began {
                    // Jogos como Free Fire podem interromper brevemente ao abrir; tenta retomar logo depois
                    self.queue.asyncAfter(deadline: .now() + 0.8) {
                        guard self.shouldBeRunning else { return }
                        self.startInternal()
                    }
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let self = self else { return }
            self.queue.async {
                self.player = nil
                self.isRunning = false
                if self.shouldBeRunning {
                    self.startInternal()
                }
            }
        }

        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            var bgTask: UIBackgroundTaskIdentifier = .invalid
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "ClipZoneKeepAlive") {
                UIApplication.shared.endBackgroundTask(bgTask)
                bgTask = .invalid
            }
            self.queue.async {
                if self.shouldBeRunning {
                    self.startInternal()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    if bgTask != .invalid {
                        UIApplication.shared.endBackgroundTask(bgTask)
                        bgTask = .invalid
                    }
                }
            }
        }
    }

    /// Gera um arquivo WAV PCM 16-bit mono silencioso em memória (sem depender de asset externo).
    private func makeSilentWavData(durationSeconds: Int, sampleRate: UInt32) -> Data? {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let numSamples = Int(sampleRate) * durationSeconds
        let dataSize = UInt32(numSamples * Int(numChannels) * Int(bitsPerSample / 8))
        let chunkSize = 36 + dataSize
        let byteRate = sampleRate * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)

        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.append(littleEndianBytes(chunkSize))
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(littleEndianBytes(UInt32(16)))
        data.append(littleEndianBytes(UInt16(1)))
        data.append(littleEndianBytes(numChannels))
        data.append(littleEndianBytes(sampleRate))
        data.append(littleEndianBytes(byteRate))
        data.append(littleEndianBytes(blockAlign))
        data.append(littleEndianBytes(bitsPerSample))
        data.append("data".data(using: .ascii)!)
        data.append(littleEndianBytes(dataSize))
        data.append(Data(count: Int(dataSize)))
        return data
    }

    private func littleEndianBytes<T: FixedWidthInteger>(_ value: T) -> Data {
        var le = value.littleEndian
        return Data(bytes: &le, count: MemoryLayout<T>.size)
    }
}
