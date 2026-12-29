import ReplayKit
import AVFoundation
import Photos

/// Extensão ReplayKit do ClipZone:
/// Mantém um buffer circular de segmentos de vídeo + áudio (.audioApp / .audioMic)
/// e salva na Galeria quando o atalho "Salvar Clipe (ClipZone)" é acionado.
final class SampleHandler: RPBroadcastSampleHandler {
    private let groupID = "group.com.clipzone.shared"
    private let segmentSeconds: TimeInterval = 5.0
    private var lastTrigger: TimeInterval = 0
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioAppInput: AVAssetWriterInput?
    private var audioMicInput: AVAssetWriterInput?
    private var currentURL: URL?
    private var segmentStart = Date()
    private var segments: [URL] = []

    private var bufferDir: URL? {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        let dir = root.appendingPathComponent("Buffer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        segments.removeAll()
        lastTrigger = UserDefaults(suiteName: groupID)?.double(forKey: "saveClipRequestedAt") ?? 0
    }

    override func broadcastFinished() {
        closeSegment()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard CMSampleBufferDataIsReady(sampleBuffer) else { return }
        switch sampleBufferType {
        case .video:
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            if writer == nil { openSegment(at: pts) }
            if let v = videoInput, v.isReadyForMoreMediaData { v.append(sampleBuffer) }
            if Date().timeIntervalSince(segmentStart) >= segmentSeconds {
                closeSegment()
                pruneSegments()
            }
            checkTrigger()
        case .audioApp:
            let want = UserDefaults(suiteName: groupID)?.object(forKey: "captureGameAudio") as? Bool ?? true
            if want, let a = audioAppInput, a.isReadyForMoreMediaData { a.append(sampleBuffer) }
        case .audioMic:
            let want = UserDefaults(suiteName: groupID)?.bool(forKey: "captureMicAudio") ?? false
            if want, let m = audioMicInput, m.isReadyForMoreMediaData { m.append(sampleBuffer) }
        @unknown default:
            break
        }
    }

    private func openSegment(at pts: CMTime) {
        guard let dir = bufferDir else { return }
        let url = dir.appendingPathComponent("seg_\(Int(Date().timeIntervalSince1970 * 1000)).mp4")
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }
        let res = UserDefaults(suiteName: groupID)?.string(forKey: "clipResolution") ?? "1080p"
        let size = res == "1440p" ? (2560, 1440) : (res == "720p" ? (1280, 720) : (1920, 1080))
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: size.0,
            AVVideoHeightKey: size.1
        ])
        v.expectsMediaDataInRealTime = true
        let aSettings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100.0]
        let aApp = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings); aApp.expectsMediaDataInRealTime = true
        let aMic = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings); aMic.expectsMediaDataInRealTime = true
        if w.canAdd(v) {
            w.add(v)
            if w.canAdd(aApp) { w.add(aApp) }
            if w.canAdd(aMic) { w.add(aMic) }
            w.startWriting()
            w.startSession(atSourceTime: pts)
            writer = w; videoInput = v; audioAppInput = aApp; audioMicInput = aMic; currentURL = url; segmentStart = Date()
        }
    }

    private func closeSegment() {
        guard let w = writer, let url = currentURL else { return }
        videoInput?.markAsFinished()
        audioAppInput?.markAsFinished()
        audioMicInput?.markAsFinished()
        w.finishWriting { [weak self] in
            if w.status == .completed { self?.segments.append(url) }
        }
        writer = nil; videoInput = nil; audioAppInput = nil; audioMicInput = nil; currentURL = nil
    }

    private func pruneSegments() {
        let dur = max(10, UserDefaults(suiteName: groupID)?.integer(forKey: "clipDuration") ?? 30)
        let keep = Int(ceil(Double(dur) / segmentSeconds)) + 2
        while segments.count > keep {
            try? FileManager.default.removeItem(at: segments.removeFirst())
        }
    }

    private func checkTrigger() {
        guard let defaults = UserDefaults(suiteName: groupID) else { return }
        let req = defaults.double(forKey: "saveClipRequestedAt")
        guard req > lastTrigger, let last = segments.last else { return }
        lastTrigger = req
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: last)
            }
        }
    }
}
