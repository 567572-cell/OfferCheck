import ReplayKit
import Vision
import CoreMedia

/// Broadcast Upload Extension: receives screen frames while you're broadcasting,
/// reads text on-device with Apple Vision, and sends detected offers to the app.
/// Frames are never saved or uploaded anywhere.
class SampleHandler: RPBroadcastSampleHandler {

    private let ocrQueue = DispatchQueue(label: "offercheck.ocr", qos: .userInitiated)
    private let lock = NSLock()
    private var busy = false
    private var lastProcessed = Date.distantPast
    private let interval: TimeInterval = 0.6   // ~1.6 reads per second
    private let tracker = OfferTracker()

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        SharedStore.shared.loadFallbacksIntoParser()
        SharedStore.shared.isBroadcasting = true
        SharedStore.shared.postDarwin(SharedStore.offerNotification)
    }

    override func broadcastFinished() {
        SharedStore.shared.isBroadcasting = false
        SharedStore.shared.postDarwin(SharedStore.offerNotification)
    }

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video else { return }

        lock.lock()
        let now = Date()
        guard !busy, now.timeIntervalSince(lastProcessed) >= interval,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            lock.unlock(); return
        }
        busy = true
        lastProcessed = now
        lock.unlock()

        var orientation = CGImagePropertyOrientation.up
        if let n = CMGetAttachment(sampleBuffer, key: RPVideoSampleOrientationKey as CFString,
                                   attachmentModeOut: nil) as? NSNumber,
           let o = CGImagePropertyOrientation(rawValue: n.uint32Value) {
            orientation = o
        }

        ocrQueue.async { [weak self] in
            guard let self else { return }
            autoreleasepool {
                let lines = self.recognise(pixelBuffer, orientation: orientation)
                self.tracker.handle(lines: lines)
            }
            self.lock.lock(); self.busy = false; self.lock.unlock()
        }
    }

    private func recognise(_ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> [String] {
        let request = VNRecognizeTextRequest()
        // .accurate reads "£" reliably. If the extension ever gets killed for memory
        // (50 MB limit), switch this to .fast.
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-GB"]
        request.minimumTextHeight = 0.012

        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: orientation, options: [:])
        do { try handler.perform([request]) } catch { return [] }

        return (request.results ?? [])
            .sorted { $0.boundingBox.midY > $1.boundingBox.midY }   // top-to-bottom
            .compactMap { $0.topCandidates(1).first?.string }
    }
}

/// Works out when an offer appears, and whether it was accepted or let go.
final class OfferTracker {
    private var current: ParsedOffer?
    private var missingFrames = 0
    private let framesBeforeRejected = 8   // ~5 seconds of no offer card

    func handle(lines: [String]) {
        let lower = lines.joined(separator: " ").lowercased()

        // Ignore frames showing OfferCheck itself (its screens carry this marker).
        if lower.contains("offercheck") { return }

        if let offer = OfferParser.parse(lines: lines) {
            missingFrames = 0
            if let cur = current, cur.isSameOffer(as: offer) { return }
            if let cur = current {   // replaced by a new offer => the old one wasn't taken
                SharedStore.shared.append(kind: .outcome, offerID: cur.id, outcome: .rejected)
            }
            current = offer
            SharedStore.shared.append(kind: .offer, offer: offer)
            return
        }

        guard let cur = current else { return }
        missingFrames += 1
        if OfferParser.looksAccepted(lower) {
            SharedStore.shared.append(kind: .outcome, offerID: cur.id, outcome: .accepted)
            current = nil
        } else if missingFrames >= framesBeforeRejected {
            SharedStore.shared.append(kind: .outcome, offerID: cur.id, outcome: .rejected)
            current = nil
        }
    }
}
