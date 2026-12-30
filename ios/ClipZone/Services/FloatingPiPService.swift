import Foundation
import UIKit
import SwiftUI
import AVKit
import AVFoundation
import CoreMedia
import CoreVideo

/// Renderiza o painel do ClipZone dentro de uma janela Picture-in-Picture (PiP)
/// nativa do iOS para que o usuário possa visualizar e acionar clipes por cima
/// de qualquer outro aplicativo (ex.: Free Fire).
final class FloatingPiPService: NSObject, ObservableObject {
    @Published private(set) var isSupported = AVPictureInPictureController.isPictureInPictureSupported()
    @Published private(set) var isActive = false
    @Published var autoStartOnBackground = true

    let sampleLayer = AVSampleBufferDisplayLayer()
    private var pipController: AVPictureInPictureController?
    private var renderTimer: Timer?
    private var currentDurationSeconds: Int = 30
    private var statusFlashText: String?
    private var flashWorkItem: DispatchWorkItem?
    private var frameIndex: Int64 = 0

    var onClipTriggered: (() -> Void)?

    override init() {
        super.init()
        sampleLayer.videoGravity = .resizeAspect
        setupPiPIfNeeded()
    }

    func setupPiPIfNeeded() {
        guard isSupported, pipController == nil else { return }
        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: sampleLayer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = autoStartOnBackground
        controller.requiresLinearPlayback = true
        pipController = controller
    }

    func updateDuration(_ seconds: Int) {
        currentDurationSeconds = seconds
        pushCurrentFrame()
    }

    func updateAutoStart(_ enabled: Bool) {
        autoStartOnBackground = enabled
        pipController?.canStartPictureInPictureAutomaticallyFromInline = enabled
    }

    func flashSavedStatus() {
        flashWorkItem?.cancel()
        statusFlashText = "✓ CLIPADO!"
        pushCurrentFrame()

        let item = DispatchWorkItem { [weak self] in
            self?.statusFlashText = nil
            self?.pushCurrentFrame()
        }
        flashWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    func startPiP() {
        setupPiPIfNeeded()
        BackgroundAudioKeepAlive.shared.start()
        pushCurrentFrame()
        startFrameTimer()

        guard let pip = pipController, !pip.isPictureInPictureActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            pip.startPictureInPicture()
        }
    }

    func stopPiP() {
        stopFrameTimer()
        if let pip = pipController, pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        }
        isActive = false
    }

    func prepareForBackgroundAutoPiP() {
        setupPiPIfNeeded()
        BackgroundAudioKeepAlive.shared.start()
        pushCurrentFrame()
        startFrameTimer()
    }

    private func startFrameTimer() {
        stopFrameTimer()
        renderTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.pushCurrentFrame()
        }
    }

    private func stopFrameTimer() {
        renderTimer?.invalidate()
        renderTimer = nil
    }

    private func pushCurrentFrame() {
        guard let image = renderPanelImage(),
              let pixelBuffer = makePixelBuffer(from: image),
              let sampleBuffer = makeSampleBuffer(from: pixelBuffer) else {
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.sampleLayer.status == .failed {
                self.sampleLayer.flush()
            }
            self.sampleLayer.enqueue(sampleBuffer)
        }
    }

    private func renderPanelImage() -> UIImage? {
        let size = CGSize(width: 480, height: 220)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            UIColor(red: 0.04, green: 0.02, blue: 0.08, alpha: 1.0).setFill()
            ctx.fill(rect)

            if let panel = UIImage(named: "ClipPanel") {
                let aspect = panel.size.width / max(1, panel.size.height)
                var drawW = size.width - 24
                var drawH = drawW / max(0.1, aspect)
                if drawH > size.height - 24 {
                    drawH = size.height - 24
                    drawW = drawH * aspect
                }
                let drawRect = CGRect(
                    x: (size.width - drawW) / 2,
                    y: (size.height - drawH) / 2 - 10,
                    width: drawW,
                    height: drawH
                )
                panel.draw(in: drawRect)
            }

            let badgeText = statusFlashText ?? "\(currentDurationSeconds)s • TOQUE PLAY P/ CLIPAR"
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: statusFlashText != nil ? 28 : 20, weight: .black),
                .foregroundColor: statusFlashText != nil ? UIColor.systemGreen : UIColor.white,
                .paragraphStyle: paragraph
            ]
            let textRect = CGRect(x: 16, y: size.height - 44, width: size.width - 32, height: 32)
            (badgeText as NSString).draw(in: textRect, withAttributes: attrs)
        }
    }

    private func makePixelBuffer(from image: UIImage) -> CVPixelBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height

        var buffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let pixelBuffer = buffer else { return nil }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else {
            return nil
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixelBuffer
    }

    private func makeSampleBuffer(from pixelBuffer: CVPixelBuffer) -> CMSampleBuffer? {
        var formatDesc: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &formatDesc
        ) == noErr, let formatDesc = formatDesc else {
            return nil
        }

        frameIndex += 1
        let pts = CMTime(value: frameIndex, timescale: 1)
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 1),
            presentationTimeStamp: pts,
            decodeTimeStamp: .invalid
        )

        var sampleBuffer: CMSampleBuffer?
        let status = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: formatDesc,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr else { return nil }
        return sampleBuffer
    }
}

extension FloatingPiPService: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = true
        }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = false
        }
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        DispatchQueue.main.async {
            self.isActive = false
        }
    }
}

extension FloatingPiPService: AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool) {
        DispatchQueue.main.async {
            self.onClipTriggered?()
            self.flashSavedStatus()
            pictureInPictureController.invalidatePlaybackState()
        }
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: CMTime(seconds: 86400, preferredTimescale: 1))
    }

    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool {
        false
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {
        pushCurrentFrame()
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.onClipTriggered?()
            self.flashSavedStatus()
            completionHandler()
        }
    }
}

/// View invisível que mantém o AVSampleBufferDisplayLayer anexado à hierarquia de janela do iOS.
struct PiPHostLayerView: UIViewRepresentable {
    let sampleLayer: AVSampleBufferDisplayLayer

    func makeUIView(context: Context) -> PiPHostUIView {
        PiPHostUIView(sampleLayer: sampleLayer)
    }

    func updateUIView(_ uiView: PiPHostUIView, context: Context) {}

    final class PiPHostUIView: UIView {
        private let sampleLayer: AVSampleBufferDisplayLayer

        init(sampleLayer: AVSampleBufferDisplayLayer) {
            self.sampleLayer = sampleLayer
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            layer.addSublayer(sampleLayer)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            sampleLayer.frame = bounds
        }
    }
}
