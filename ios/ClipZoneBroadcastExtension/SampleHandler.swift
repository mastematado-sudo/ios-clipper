import ReplayKit
import AVFoundation
import Photos
import UserNotifications

/// Extensão ReplayKit do iOS Clipper:
/// Mantém um buffer circular de segmentos de 5s e, quando o usuário aciona
/// "Salvar Clipe" (30s / 45s / 60s / 120s), junta todos os segmentos recentes
/// com AVMutableComposition em um único vídeo .mp4 na Galeria do iPhone.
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
    private var isExporting = false
    private let queue = DispatchQueue(label: "com.clipzone.buffer")

    private var bufferDir: URL? {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            return FileManager.default.temporaryDirectory.appendingPathComponent("ClipZoneBuffer", isDirectory: true)
        }
        let dir = root.appendingPathComponent("Buffer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        queue.sync {
            segments.removeAll()
            lastTrigger = UserDefaults(suiteName: groupID)?.double(forKey: "saveClipRequestedAt") ?? 0
        }
    }

    override func broadcastFinished() {
        queue.sync {
            closeSegment()
        }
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
        let defaults = UserDefaults(suiteName: groupID)
        let res = defaults?.string(forKey: "clipResolution") ?? "1080p"
        let size = res == "1440p" ? (2560, 1440) : (res == "720p" ? (1280, 720) : (1920, 1080))
        let bitrateMbps = max(6, defaults?.integer(forKey: "clipBitrateMbps") ?? 12)
        let codecKey: AVVideoCodecType = (defaults?.string(forKey: "clipCodec") == "H264") ? .h264 : .hevc

        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codecKey,
            AVVideoWidthKey: size.0,
            AVVideoHeightKey: size.1,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrateMbps * 1_000_000,
                AVVideoExpectedSourceFrameRateKey: defaults?.integer(forKey: "clipFPS") ?? 60
            ]
        ])
        v.expectsMediaDataInRealTime = true
        let aSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: 2,
            AVSampleRateKey: 44100.0,
            AVEncoderBitRateKey: 128_000
        ]
        let aApp = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
        aApp.expectsMediaDataInRealTime = true
        let aMic = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
        aMic.expectsMediaDataInRealTime = true

        if w.canAdd(v) {
            w.add(v)
            if w.canAdd(aApp) { w.add(aApp) }
            if w.canAdd(aMic) { w.add(aMic) }
            w.startWriting()
            w.startSession(atSourceTime: pts)
            writer = w
            videoInput = v
            audioAppInput = aApp
            audioMicInput = aMic
            currentURL = url
            segmentStart = Date()
        }
    }

    private func closeSegment() {
        guard let w = writer, let url = currentURL else { return }
        videoInput?.markAsFinished()
        audioAppInput?.markAsFinished()
        audioMicInput?.markAsFinished()
        w.finishWriting { [weak self] in
            if w.status == .completed {
                self?.queue.async {
                    self?.segments.append(url)
                }
            }
        }
        writer = nil
        videoInput = nil
        audioAppInput = nil
        audioMicInput = nil
        currentURL = nil
    }

    private func pruneSegments() {
        let dur = max(10, UserDefaults(suiteName: groupID)?.integer(forKey: "clipDuration") ?? 30)
        let keep = Int(ceil(Double(dur) / segmentSeconds)) + 2
        while segments.count > keep {
            let old = segments.removeFirst()
            try? FileManager.default.removeItem(at: old)
        }
    }

    private func checkTrigger() {
        guard !isExporting, let defaults = UserDefaults(suiteName: groupID) else { return }
        let req = defaults.double(forKey: "saveClipRequestedAt")
        guard req > lastTrigger else { return }
        lastTrigger = req

        let targetSeconds = Double(max(10, defaults.integer(forKey: "clipDuration") > 0 ? defaults.integer(forKey: "clipDuration") : 30))
        let countNeeded = max(1, Int(ceil(targetSeconds / segmentSeconds)))
        let selected = Array(segments.suffix(countNeeded))
        guard !selected.isEmpty else { return }

        isExporting = true
        let urlsToMerge = selected
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.mergeAndSaveToPhotos(urls: urlsToMerge) {
                self?.queue.async {
                    self?.isExporting = false
                }
            }
        }
    }

    private func mergeAndSaveToPhotos(urls: [URL], completion: @escaping () -> Void) {
        guard let dir = bufferDir else { completion(); return }
        let composition = AVMutableComposition()
        guard let compVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            completion(); return
        }
        let compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor = CMTime.zero

        for url in urls {
            let asset = AVURLAsset(url: url)
            guard let vTrack = asset.tracks(withMediaType: .video).first else { continue }
            let duration = asset.duration
            guard duration.isNumeric, duration.seconds > 0 else { continue }
            let range = CMTimeRange(start: .zero, duration: duration)
            do {
                try compVideo.insertTimeRange(range, of: vTrack, at: cursor)
                if let aTrack = asset.tracks(withMediaType: .audio).first {
                    try compAudio?.insertTimeRange(range, of: aTrack, at: cursor)
                }
                cursor = CMTimeAdd(cursor, duration)
            } catch {
                continue
            }
        }

        guard cursor.seconds > 0 else { completion(); return }
        let outURL = dir.appendingPathComponent("clip_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            completion(); return
        }
        exporter.outputURL = outURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        exporter.exportAsynchronously {
            guard exporter.status == .completed else {
                completion(); return
            }
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    try? FileManager.default.removeItem(at: outURL)
                    completion(); return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outURL)
                }) { [weak self] success, _ in
                    try? FileManager.default.removeItem(at: outURL)
                    if success {
                        self?.notifySaved(seconds: Int(cursor.seconds.rounded()))
                    }
                    completion()
                }
            }
        }
    }

    private func notifySaved(seconds: Int) {
        let content = UNMutableNotificationContent()
        content.title = "iOS Clipper"
        content.body = "✓ Últimos \(seconds)s salvos na Galeria! Continua gravando."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "clip_saved_\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
