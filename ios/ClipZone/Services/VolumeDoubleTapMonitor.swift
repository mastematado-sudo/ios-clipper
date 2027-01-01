import Foundation
import AVFoundation

/// Detecta 2 toques rápidos no botão Aumentar Volume (+) (ou qualquer botão de volume, se configurado)
/// tanto com o app aberto quanto em segundo plano (enquanto o keep-alive de áudio está ativo).
final class VolumeDoubleTapMonitor: NSObject {
    private let stateQueue = DispatchQueue(label: "com.clipzone.volume.monitor")
    private var lastVolume: Float = AVAudioSession.sharedInstance().outputVolume
    private var lastTapDate: Date?
    private var observation: NSKeyValueObservation?
    private var interruptionObserver: NSObjectProtocol?

    var doubleTapWindow: TimeInterval = 0.80
    var acceptVolumeDownToo: Bool = false
    var onDoubleVolumeUp: (() -> Void)?

    func start(keepAliveInBackground: Bool = true) {
        stop()

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        if keepAliveInBackground {
            BackgroundAudioKeepAlive.shared.start()
        }

        stateQueue.sync {
            self.lastVolume = session.outputVolume
            self.lastTapDate = nil
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            guard let self = self else { return }
            self.stateQueue.async {
                self.lastVolume = AVAudioSession.sharedInstance().outputVolume
                self.lastTapDate = nil
            }
        }

        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self = self, let newVal = change.newValue else { return }
            self.stateQueue.async {
                let delta = newVal - self.lastVolume
                self.lastVolume = newVal

                let validTap = self.acceptVolumeDownToo ? (abs(delta) > 0.001) : (delta > 0.001)
                guard validTap else { return }

                let now = Date()
                if let prev = self.lastTapDate, now.timeIntervalSince(prev) <= self.doubleTapWindow {
                    self.lastTapDate = nil
                    DispatchQueue.main.async {
                        self.onDoubleVolumeUp?()
                    }
                } else {
                    self.lastTapDate = now
                }
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        if let obs = interruptionObserver {
            NotificationCenter.default.removeObserver(obs)
            interruptionObserver = nil
        }
        stateQueue.async {
            self.lastTapDate = nil
        }
    }
}
