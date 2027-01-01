import ReplayKit
import AVFoundation
import Photos
import UserNotifications

/// Extensão ReplayKit do iOS Clipper:
/// Otimizada para respeitar o limite rígido de 50 MB de RAM do iOS em Broadcast Extensions:
/// - Processa frames de forma síncrona dentro de `autoreleasepool` (sem acumular CMSampleBuffer na memória)
/// - Grava em segmentos de 5s sem B-frames e com keyframe a cada 1s
/// - Exporta com `AVAssetExportPresetPassthrough` (sem re-codificar, quase zero RAM/CPU)
final class SampleHandler: RPBroadcastSampleHandler {
    private let groupID = "group.com.clipzone.shared"
    private let darwinNotificationName = "com.clipzone.saveClip" as CFString
    private let segmentSeconds: TimeInterval = 5.0
    private var lastTrigger: TimeInterval = 0
    private var lastHeartbeat = Date.distantPast
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioAppInput: AVAssetWriterInput?
    private var audioMicInput: AVAssetWriterInput?
    private var currentURL: URL?
    private var currentVideoSize: (Int, Int) = (0, 0)
    private var segmentStart = Date()
    private var segments: [URL] = []
    private var isExporting = false
    private var isClosingSegment = false
    private let queue = DispatchQueue(label: "com.clipzone.buffer")

    private var bufferDir: URL? {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            return FileManager.default.temporaryDirectory.appendingPathComponent("ClipZoneBuffer", isDirectory: true)
        }
        let dir = root.appendingPathComponent("Buffer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var triggerFileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("clip_trigger.txt")
    }

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        queue.sync {
            cleanupOldFiles()
            segments.removeAll()
            lastTrigger = readLatestTriggerTimestamp()
            updateBroadcastStatus(active: true)
        }
        registerDarwinObserver()
        notifyMessage(title: "iOS Clipper", body: "● Gravador ativo! Abra o Free Fire e aperte 2x Volume (+) para clipar.")
    }

    override func broadcastFinished() {
        unregisterDarwinObserver()
        queue.sync {
            closeSegmentSync()
            updateBroadcastStatus(active: false)
        }
    }

    deinit {
        unregisterDarwinObserver()
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard CMSampleBufferDataIsReady(sampleBuffer) else { return }

        // Processamento síncrono + autoreleasepool evita que CMSampleBuffers se acumulem na RAM
        // e estourem o limite de 50 MB da Broadcast Extension no iOS.
        queue.sync {
            autoreleasepool {
                switch sampleBufferType {
                case .video:
                    guard !self.isClosingSegment else { return }
                    let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                    let targetSize = self.targetDimensions(for: sampleBuffer)

                    if let w = self.writer, w.status == .failed {
                        self.resetFailedWriter()
                    }

                    if let w = self.writer, (self.currentVideoSize.0 != targetSize.0 || self.currentVideoSize.1 != targetSize.1) {
                        self.closeSegmentAsync {
                            self.openSegment(at: pts, size: targetSize)
                        }
                        return
                    } else if self.writer == nil {
                        self.openSegment(at: pts, size: targetSize)
                    }

                    if let w = self.writer, w.status == .writing, let v = self.videoInput, v.isReadyForMoreMediaData {
                        v.append(sampleBuffer)
                    }

                    let now = Date()
                    if now.timeIntervalSince(self.lastHeartbeat) >= 2.0 {
                        self.lastHeartbeat = now
                        self.updateBroadcastStatus(active: true)
                    }

                    if now.timeIntervalSince(self.segmentStart) >= self.segmentSeconds {
                        self.closeSegmentAsync {
                            self.pruneSegments()
                        }
                    }
                    self.checkTriggerOnQueue()

                case .audioApp:
                    let want = UserDefaults(suiteName: self.groupID)?.object(forKey: "captureGameAudio") as? Bool ?? true
                    if want, let w = self.writer, w.status == .writing, let a = self.audioAppInput, a.isReadyForMoreMediaData {
                        a.append(sampleBuffer)
                    }

                case .audioMic:
                    let want = UserDefaults(suiteName: self.groupID)?.bool(forKey: "captureMicAudio") ?? false
                    if want, let w = self.writer, w.status == .writing, let m = self.audioMicInput, m.isReadyForMoreMediaData {
                        m.append(sampleBuffer)
                    }

                @unknown default:
                    break
                }
            }
        }
    }

    private func cleanupOldFiles() {
        guard let dir = bufferDir,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        for file in files {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func resetFailedWriter() {
        if let url = currentURL {
            try? FileManager.default.removeItem(at: url)
        }
        writer = nil
        videoInput = nil
        audioAppInput = nil
        audioMicInput = nil
        currentURL = nil
        currentVideoSize = (0, 0)
    }

    private func updateBroadcastStatus(active: Bool) {
        guard let defaults = UserDefaults(suiteName: groupID) else { return }
        defaults.set(active, forKey: "isBroadcastActive")
        defaults.set(Date().timeIntervalSince1970, forKey: "broadcastHeartbeat")
        defaults.synchronize()
    }

    private func targetDimensions(for sampleBuffer: CMSampleBuffer) -> (Int, Int) {
        let defaults = UserDefaults(suiteName: groupID)
        let res = defaults?.string(forKey: "clipResolution") ?? "1080p"
        let maxLongEdge: Double = res == "1440p" ? 2560 : (res == "720p" ? 1280 : 1920)

        guard let desc = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            return (Int(maxLongEdge), Int(maxLongEdge * 9.0 / 16.0))
        }
        let dims = CMVideoFormatDescriptionGetDimensions(desc)
        let srcW = max(2, Double(dims.width))
        let srcH = max(2, Double(dims.height))
        let longEdge = max(srcW, srcH)
        let scale = min(1.0, maxLongEdge / longEdge)

        var outW = Int((srcW * scale).rounded())
        var outH = Int((srcH * scale).rounded())
        if outW % 2 != 0 { outW -= 1 }
        if outH % 2 != 0 { outH -= 1 }
        return (max(2, outW), max(2, outH))
    }

    private func registerDarwinObserver() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(
            center,
            pointer,
            { _, observer, _, _, _ in
                guard let observer = observer else { return }
                let handler = Unmanaged<SampleHandler>.fromOpaque(observer).takeUnretainedValue()
                handler.queue.async {
                    handler.handleExternalTrigger()
                }
            },
            darwinNotificationName,
            nil,
            .deliverImmediately
        )
    }

    private func unregisterDarwinObserver() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterRemoveObserver(center, pointer, CFNotificationName(darwinNotificationName), nil)
    }

    private func readLatestTriggerTimestamp() -> TimeInterval {
        let defaults = UserDefaults(suiteName: groupID)
        defaults?.synchronize()
        var ts = defaults?.double(forKey: "saveClipRequestedAt") ?? 0
        if let fileURL = triggerFileURL,
           let raw = try? String(contentsOf: fileURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           let fileTs = TimeInterval(raw) {
            ts = max(ts, fileTs)
        }
        return ts
    }

    private func openSegment(at pts: CMTime, size: (Int, Int)) {
        guard let dir = bufferDir else { return }
        let url = dir.appendingPathComponent("seg_\(Int(Date().timeIntervalSince1970 * 1000)).mp4")
        guard let w = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }
        let defaults = UserDefaults(suiteName: groupID)
        let configuredBitrate = defaults?.integer(forKey: "clipBitrateMbps") ?? 10
        let bitrateMbps = max(6, min(18, configuredBitrate > 0 ? configuredBitrate : 10))
        let codecKey: AVVideoCodecType = (defaults?.string(forKey: "clipCodec") == "H264") ? .h264 : .hevc
        let fps = max(30, min(60, defaults?.integer(forKey: "clipFPS") ?? 60))

        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codecKey,
            AVVideoWidthKey: size.0,
            AVVideoHeightKey: size.1,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrateMbps * 1_000_000,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalDurationKey: 1.0,
                AVVideoAllowFrameReorderingKey: false
            ]
        ])
        v.expectsMediaDataInRealTime = true

        let aSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: 2,
            AVSampleRateKey: 44100.0,
            AVEncoderBitRateKey: 128_000
        ]
        let wantGameAudio = defaults?.object(forKey: "captureGameAudio") as? Bool ?? true
        let wantMicAudio = defaults?.bool(forKey: "captureMicAudio") ?? false

        var aApp: AVAssetWriterInput?
        var aMic: AVAssetWriterInput?

        if w.canAdd(v) {
            w.add(v)
            if wantGameAudio {
                let appIn = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
                appIn.expectsMediaDataInRealTime = true
                if w.canAdd(appIn) {
                    w.add(appIn)
                    aApp = appIn
                }
            }
            if wantMicAudio {
                let micIn = AVAssetWriterInput(mediaType: .audio, outputSettings: aSettings)
                micIn.expectsMediaDataInRealTime = true
                if w.canAdd(micIn) {
                    w.add(micIn)
                    aMic = micIn
                }
            }

            if w.startWriting() {
                w.startSession(atSourceTime: pts)
                writer = w
                videoInput = v
                audioAppInput = aApp
                audioMicInput = aMic
                currentURL = url
                currentVideoSize = size
                segmentStart = Date()
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func closeSegmentAsync(completion: (() -> Void)?) {
        guard let w = writer, let url = currentURL else {
            completion?()
            return
        }
        isClosingSegment = true
        let vIn = videoInput
        let aIn = audioAppInput
        let mIn = audioMicInput

        writer = nil
        videoInput = nil
        audioAppInput = nil
        audioMicInput = nil
        currentURL = nil
        currentVideoSize = (0, 0)

        vIn?.markAsFinished()
        aIn?.markAsFinished()
        mIn?.markAsFinished()

        w.finishWriting { [weak self] in
            guard let self = self else { completion?(); return }
            self.queue.async {
                self.isClosingSegment = false
                if w.status == .completed {
                    self.segments.append(url)
                } else {
                    try? FileManager.default.removeItem(at: url)
                }
                completion?()
            }
        }
    }

    private func closeSegmentSync() {
        guard let w = writer, let url = currentURL else { return }
        videoInput?.markAsFinished()
        audioAppInput?.markAsFinished()
        audioMicInput?.markAsFinished()
        writer = nil
        videoInput = nil
        audioAppInput = nil
        audioMicInput = nil
        currentURL = nil
        currentVideoSize = (0, 0)

        let sem = DispatchSemaphore(value: 0)
        w.finishWriting {
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 2.0)
        if w.status == .completed {
            segments.append(url)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func pruneSegments() {
        let dur = max(10, UserDefaults(suiteName: groupID)?.integer(forKey: "clipDuration") ?? 30)
        let keep = Int(ceil(Double(dur) / segmentSeconds)) + 2
        while segments.count > keep {
            let old = segments.removeFirst()
            try? FileManager.default.removeItem(at: old)
        }
    }

    private func checkTriggerOnQueue() {
        guard !isExporting else { return }
        let req = readLatestTriggerTimestamp()
        guard req > lastTrigger else { return }
        lastTrigger = req
        exportCurrentClipOnQueue()
    }

    private func handleExternalTrigger() {
        guard !isExporting else { return }
        let req = readLatestTriggerTimestamp()
        lastTrigger = max(lastTrigger, req)
        exportCurrentClipOnQueue()
    }

    private func exportCurrentClipOnQueue() {
        isExporting = true
        closeSegmentAsync { [weak self] in
            guard let self = self else { return }
            let defaults = UserDefaults(suiteName: self.groupID)
            let configured = defaults?.integer(forKey: "clipDuration") ?? 30
            let targetSeconds = Double(max(10, configured > 0 ? configured : 30))
            let countNeeded = max(1, Int(ceil(targetSeconds / self.segmentSeconds)))
            let selected = Array(self.segments.suffix(countNeeded))
            guard !selected.isEmpty else {
                self.isExporting = false
                self.notifyMessage(title: "iOS Clipper", body: "Buffer ainda vazio. Aguarde 2 segundos após iniciar a gravação.")
                return
            }

            DispatchQueue.global(qos: .userInitiated).async {
                self.mergeAndSaveToPhotos(urls: selected) {
                    self.queue.async {
                        self.isExporting = false
                    }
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
        var compAudio: AVMutableCompositionTrack?
        var cursor = CMTime.zero

        for url in urls {
            let asset = AVURLAsset(url: url)
            guard let vTrack = asset.tracks(withMediaType: .video).first else { continue }
            let rawDuration = vTrack.timeRange.duration.isNumeric && vTrack.timeRange.duration.seconds > 0
                ? vTrack.timeRange.duration
                : asset.duration
            guard rawDuration.isNumeric, rawDuration.seconds > 0 else { continue }
            let range = CMTimeRange(start: .zero, duration: rawDuration)
            do {
                try compVideo.insertTimeRange(range, of: vTrack, at: cursor)
                if let aTrack = asset.tracks(withMediaType: .audio).first {
                    let aDur = min(rawDuration, aTrack.timeRange.duration)
                    if aDur.isNumeric && aDur.seconds > 0 {
                        if compAudio == nil {
                            compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                        }
                        try? compAudio?.insertTimeRange(CMTimeRange(start: .zero, duration: aDur), of: aTrack, at: cursor)
                    }
                }
                cursor = CMTimeAdd(cursor, rawDuration)
            } catch {
                continue
            }
        }

        guard cursor.seconds > 0 else {
            notifyMessage(title: "iOS Clipper", body: "Nenhum quadro válido no buffer ainda. Tente novamente em 3s.")
            completion()
            return
        }
        let outURL = dir.appendingPathComponent("clip_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        let totalSeconds = Int(cursor.seconds.rounded())
        exportComposition(
            composition,
            outputURL: outURL,
            preset: AVAssetExportPresetPassthrough,
            fallbackPreset: AVAssetExportPresetHighestQuality,
            seconds: totalSeconds,
            completion: completion
        )
    }

    private func exportComposition(
        _ composition: AVMutableComposition,
        outputURL outURL: URL,
        preset: String,
        fallbackPreset: String?,
        seconds: Int,
        completion: @escaping () -> Void
    ) {
        try? FileManager.default.removeItem(at: outURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: preset) else {
            if let fb = fallbackPreset {
                exportComposition(composition, outputURL: outURL, preset: fb, fallbackPreset: nil, seconds: seconds, completion: completion)
            } else {
                notifyMessage(title: "iOS Clipper", body: "Não foi possível criar exportador de vídeo.")
                completion()
            }
            return
        }
        exporter.outputURL = outURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        exporter.exportAsynchronously {
            guard exporter.status == .completed else {
                try? FileManager.default.removeItem(at: outURL)
                if let fb = fallbackPreset {
                    self.exportComposition(composition, outputURL: outURL, preset: fb, fallbackPreset: nil, seconds: seconds, completion: completion)
                } else {
                    self.notifyMessage(title: "iOS Clipper", body: "Falha ao exportar clipe (\(exporter.error?.localizedDescription ?? "erro")).")
                    completion()
                }
                return
            }
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    try? FileManager.default.removeItem(at: outURL)
                    self.notifyMessage(title: "iOS Clipper", body: "Permita acesso às Fotos para salvar o clipe direto na Galeria.")
                    completion(); return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outURL)
                }) { [weak self] success, _ in
                    try? FileManager.default.removeItem(at: outURL)
                    if success {
                        self?.notifySaved(seconds: seconds)
                    } else {
                        self?.notifyMessage(title: "iOS Clipper", body: "Falha ao salvar o vídeo na Galeria.")
                    }
                    completion()
                }
            }
        }
    }

    private func notifySaved(seconds: Int) {
        notifyMessage(title: "iOS Clipper", body: "✓ Últimos \(seconds)s salvos direto na Galeria!")
    }

    private func notifyMessage(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "clip_saved_\(Int(Date().timeIntervalSince1970 * 1000))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
