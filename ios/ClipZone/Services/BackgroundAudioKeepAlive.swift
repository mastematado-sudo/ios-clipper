import Foundation
import AVFoundation

/// Mantém a sessão de áudio ativa em segundo plano (.playback + .mixWithOthers)
/// para que o painel Picture-in-Picture e o monitor de botão de volume continuem
/// funcionando enquanto o usuário joga outros aplicativos.
final class BackgroundAudioKeepAlive {
    static let shared = BackgroundAudioKeepAlive()

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private(set) var isRunning = false
    private let queue = DispatchQueue(label: "com.clipzone.keepalive")

    private init() {}

    func start() {
        queue.async { [weak self] in
            guard let self = self, !self.isRunning else { return }
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
            } catch {
                return
            }

            let eng = AVAudioEngine()
            let node = AVAudioPlayerNode()
            let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)
            guard let format = format,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100) else {
                return
            }
            buffer.frameLength = 44100
            if let channelData = buffer.floatChannelData {
                memset(channelData[0], 0, Int(buffer.frameLength) * MemoryLayout<Float>.size)
            }

            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: format)
            eng.mainMixerNode.outputVolume = 0.001

            do {
                try eng.start()
                node.scheduleBuffer(buffer, at: nil, options: .loops)
                node.play()
                self.engine = eng
                self.playerNode = node
                self.isRunning = true
            } catch {
                eng.stop()
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self = self, self.isRunning else { return }
            self.playerNode?.stop()
            self.engine?.stop()
            self.playerNode = nil
            self.engine = nil
            self.isRunning = false
        }
    }
}
