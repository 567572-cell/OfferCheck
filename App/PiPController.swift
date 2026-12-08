import AVKit
import SwiftUI
import UIKit

/// Shows the verdict card as a Picture-in-Picture window floating over the
/// Uber Eats / Deliveroo app. Works by feeding rendered card images into an
/// AVSampleBufferDisplayLayer (iOS 15+ PiP API).
@MainActor
final class PiPController: NSObject, ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var isPossible = false

    let displayLayer = AVSampleBufferDisplayLayer()
    private var pip: AVPictureInPictureController?
    private var possibleObs: NSKeyValueObservation?
    private var refresh: Timer?
    private var lastImage: CGImage?

    static let cardSize = CGSize(width: 340, height: 190)

    override init() {
        super.init()
        displayLayer.videoGravity = .resizeAspect
    }

    /// Call once the layer is inside a visible view (see PiPHostView).
    func setUpIfNeeded() {
        guard pip == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        configureAudioSession()
        let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: displayLayer,
                                                                playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.requiresLinearPlayback = true
        pip = controller
        possibleObs = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] c, _ in
            Task { @MainActor in self?.isPossible = c.isPictureInPicturePossible }
        }
        // Re-send the current frame every second so the window never goes blank.
        refresh = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let img = self.lastImage else { return }
                self.enqueue(img)
            }
        }
    }

    func start() { setUpIfNeeded(); pip?.startPictureInPicture() }
    func stop() { pip?.stopPictureInPicture() }

    func show(record: OfferRecord?, waitingText: String, costs: Bool = false) {
        let view = VerdictCardView(record: record, waitingText: waitingText, showNet: costs)
            .frame(width: Self.cardSize.width, height: Self.cardSize.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let img = renderer.cgImage else { return }
        lastImage = img
        enqueue(img)
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
        try? session.setActive(true)
    }

    private func enqueue(_ image: CGImage) {
        if displayLayer.status == .failed { displayLayer.flush() }
        guard let sb = Self.sampleBuffer(from: image) else { return }
        displayLayer.enqueue(sb)
    }

    private static func sampleBuffer(from image: CGImage) -> CMSampleBuffer? {
        let w = image.width, h = image.height
        var pb: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any]
        ]
        guard CVPixelBufferCreate(kCFAllocatorDefault, w, h, kCVPixelFormatType_32BGRA,
                                  attrs as CFDictionary, &pb) == kCVReturnSuccess, let pixel = pb else { return nil }
        CVPixelBufferLockBaseAddress(pixel, [])
        let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: w, height: h,
                            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixel),
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        ctx?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(pixel, [])

        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixel,
                                                     formatDescriptionOut: &format)
        guard let fmt = format else { return nil }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var buffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pixel,
                                                 formatDescription: fmt, sampleTiming: &timing,
                                                 sampleBufferOut: &buffer)
        if let buffer, let arr = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: true),
           CFArrayGetCount(arr) > 0 {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(arr, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return buffer
    }
}

extension PiPController: AVPictureInPictureControllerDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = true }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = false }
    }
}

extension PiPController: AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)   // "live" – no scrubber
    }
    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController,
                                                didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval: CMTime,
                                                completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

/// Hosts the display layer in the app UI (doubles as an in-app preview of the card).
struct PiPHostView: UIViewRepresentable {
    let controller: PiPController

    final class LayerView: UIView {
        var hosted: CALayer?
        override func layoutSubviews() {
            super.layoutSubviews()
            hosted?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> LayerView {
        let v = LayerView()
        v.backgroundColor = .black
        v.layer.cornerRadius = 14
        v.clipsToBounds = true
        v.layer.addSublayer(controller.displayLayer)
        v.hosted = controller.displayLayer
        DispatchQueue.main.async { controller.setUpIfNeeded() }
        return v
    }

    func updateUIView(_ uiView: LayerView, context: Context) {}
}
