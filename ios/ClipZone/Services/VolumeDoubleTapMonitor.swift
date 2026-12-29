import Foundation
import AVFoundation

/// Detecta 2 toques rápidos no botão Aumentar Volume (+) enquanto o app está aberto
/// e dispara o clipe sem parar a gravação.
final class VolumeDoubleTapMonitor: NSObject {
    private var lastVolume: Float = AVAudioSession.sharedInstance().outputVolume
    private var lastUpTap: Date?
    private var observation: NSKeyValueObservation?
    var onDoubleVolumeUp: (() -> Void)?

    func start() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        lastVolume = session.outputVolume

        observation = session.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let self = self, let newVal = change.newValue else { return }
            let increased = newVal > self.lastVolume
            self.lastVolume = newVal
            guard increased else { return }

            let now = Date()
            if let prev = self.lastUpTap, now.timeIntervalSince(prev) <= 0.65 {
                self.lastUpTap = nil
                DispatchQueue.main.async {
                    self.onDoubleVolumeUp?()
                }
            } else {
                self.lastUpTap = now
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
    }
}
