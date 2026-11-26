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

    private var lastSeq: Int {
        get { UserDefaults.standard.integer(forKey: "monitor.lastSeq") }
        set { UserDefaults.standard.set(newValue, forKey: "monitor.lastSeq") }
    }
    private var poll: Timer?

    init(settings: SettingsStore, history: HistoryStore, shift: ShiftTracker, pip: PiPController) {
        self.settings = settings
        self.history = history
        self.shift = shift
        self.pip = pip
        latest = history.records.first
        observeDarwin()
        // Safety net in case a ping is missed.
        poll = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pull() }
        }
        refreshCard()
    }

    private func observeDarwin() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        CFNotificationCenterAddObserver(center, observer, { _, observer, _, _, _ in
            guard let observer else { return }
            let me = Unmanaged<OfferMonitor>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in me.pull() }
        }, SharedStore.offerNotification as CFString, nil, .deliverImmediately)
    }

    func pull() {
        let broadcasting = SharedStore.shared.isBroadcasting
        if broadcasting != isBroadcasting { isBroadcasting = broadcasting; refreshCard() }

        let events = SharedStore.shared.events(after: lastSeq)
        guard !events.isEmpty else { return }
        for e in events {
            lastSeq = max(lastSeq, e.seq)
            switch e.kind {
            case .offer:
                guard let offer = e.offer else { continue }
                let record = OfferRecord(offer: offer, rating: Scorer.rate(offer, settings: settings), outcome: .pending)
                history.add(record)
                latest = record
                refreshCard()
                if settings.s.speakVerdicts { speaker.say(record, details: settings.s.speakDetails) }
            case .outcome:
                guard let id = e.offerID, let outcome = e.outcome else { continue }
                history.setOutcome(outcome, for: id)
                if latest?.id == id { latest?.outcome = outcome; refreshCard() }
            }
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
