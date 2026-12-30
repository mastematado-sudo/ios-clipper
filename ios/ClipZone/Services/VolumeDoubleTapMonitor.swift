import Foundation
import AVFoundation

/// Detecta 2 toques rápidos no botão Aumentar Volume (+) tanto com o app aberto
/// quanto em segundo plano (enquanto a sessão de áudio está ativa) e dispara o clipe.
final class VolumeDoubleTapMonitor: NSObject {
    private let stateQueue = DispatchQueue(label: "com.clipzone.volume.monitor")
    private var lastVolume: Float = AVAudioSession.sharedInstance().outputVolume
    private var lastUpTap: Date?
    private var observation: NSKeyValueObservation?
    private var keepAliveActive = false

    var doubleTapWindow: TimeInterval = 0.65
    var onDoubleVolumeUp: (() -> Void)?

    func start(keepAliveInBackground: Bool = true) {
        stop()

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        if keepAliveInBackground {
            BackgroundAudioKeepAlive.shared.start()
            keepAliveActive = true
        }

        stateQueue.sync {
            self.lastVolume = session.outputVolume
            self.lastUpTap = nil
        }

        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self = self, let newVal = change.newValue else { return }
            self.stateQueue.async {
                let increased = newVal > self.lastVolume + 0.001
                self.lastVolume = newVal
                guard increased else { return }

                let now = Date()
                if let prev = self.lastUpTap, now.timeIntervalSince(prev) <= self.doubleTapWindow {
                    self.lastUpTap = nil
                    DispatchQueue.main.async {
                        self.onDoubleVolumeUp?()
                    }
                } else {
                    self.lastUpTap = now
                }
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        keepAliveActive = false
        stateQueue.async {
            self.lastUpTap = nil
        }
    }
}
