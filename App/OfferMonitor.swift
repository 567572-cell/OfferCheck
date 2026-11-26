import Foundation
import SwiftUI

/// Receives offers from the screen-reader extension, rates them, saves them,
/// updates the floating card and speaks the verdict.
@MainActor
final class OfferMonitor: ObservableObject {
    @Published private(set) var latest: OfferRecord?
    @Published private(set) var isBroadcasting = false

    let settings: SettingsStore
    let history: HistoryStore
    let shift: ShiftTracker
    let pip: PiPController
    private let speaker = Speaker()

    private var poll: Timer?
    private let receiver = DarwinReceiver()
    private var lastHeartbeat = Date.distantPast
    private var shortIDs: [Int: UUID] = [:]   // extension's short id -> saved offer id

    init(settings: SettingsStore, history: HistoryStore, shift: ShiftTracker, pip: PiPController) {
        self.settings = settings
        self.history = history
        self.shift = shift
        self.pip = pip
        latest = history.records.first
        receiver.onHeartbeat = { [weak self] in
            Task { @MainActor in self?.lastHeartbeat = Date(); self?.updateBroadcasting() }
        }
        receiver.onStopped = { [weak self] in
            Task { @MainActor in self?.lastHeartbeat = .distantPast; self?.updateBroadcasting() }
        }
        receiver.onMessage = { [weak self] msg in
            Task { @MainActor in self?.handle(msg) }
        }
        poll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateBroadcasting() }
        }
        refreshCard()
    }

    private func updateBroadcasting() {
        let alive = Date().timeIntervalSince(lastHeartbeat) < 8
        if alive != isBroadcasting { isBroadcasting = alive; refreshCard() }
    }

    /// [1, platform, farePence, milesx100, minutesx10, estimated, stops, shortID]
    /// [2, shortID, 1=accepted / 2=passed]
    private func handle(_ m: [Int]) {
        if m.count == 8, m[0] == 1 {
            let platforms = DeliveryPlatform.allCases
            let offer = ParsedOffer(platform: platforms[min(max(m[1], 0), platforms.count - 1)],
                                    fare: Double(m[2]) / 100, miles: Double(m[3]) / 100,
                                    minutes: max(Double(m[4]) / 10, 1), minutesEstimated: m[5] == 1,
                                    stops: max(m[6], 1), seenAt: Date())
            shortIDs[m[7]] = offer.id
            let record = OfferRecord(offer: offer, rating: Scorer.rate(offer, settings: settings), outcome: .pending)
            history.add(record)
            latest = record
            refreshCard()
            if settings.s.speakVerdicts { speaker.say(record, details: settings.s.speakDetails) }
        } else if m.count == 3, m[0] == 2, let id = shortIDs[m[1]] {
            let outcome: OfferOutcome = m[2] == 1 ? .accepted : .rejected
            history.setOutcome(outcome, for: id)
            if latest?.id == id { latest?.outcome = outcome; refreshCard() }
        }
    }

    /// Manually re-rate the latest offer (e.g. after changing your standards).
    func rerateLatest() {
        guard var rec = latest else { return }
        rec.rating = Scorer.rate(rec.offer, settings: settings)
        latest = rec
        refreshCard()
    }

    func refreshCard() {
        let waiting = isBroadcasting ? "Watching for offers…" : "Screen reading is off"
        pip.show(record: latest, waitingText: waiting)
    }
}
