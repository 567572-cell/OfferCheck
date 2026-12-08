import Foundation
import SwiftUI
import AudioToolbox
import UserNotifications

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
        AppExpiry.scheduleReminders()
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
        if alive != isBroadcasting {
            let wasAlive = isBroadcasting
            isBroadcasting = alive
            refreshCard()
            if wasAlive, !alive, shift.isOnShift, settings.s.alertIfReaderStops { warnReaderStopped() }
        }
        // Clear an old offer off the card after 10 minutes so it doesn't look current.
        if cardShowsOffer, let l = latest, Date().timeIntervalSince(l.offer.seenAt) > 600 {
            cardShowsOffer = false
            refreshCard()
        }
    }

    private var cardShowsOffer = false

    private func warnReaderStopped() {
        speaker.sayText("Screen reading has stopped. Open OfferCheck to restart it.")
        let content = UNMutableNotificationContent()
        content.title = "Screen reading stopped"
        content.body = "OfferCheck can't see offers. Open it and start the broadcast again."
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "reader-stopped",
                                                                     content: content, trigger: nil))
    }

    private func announce(_ record: OfferRecord) {
        if settings.s.chimes {
            // Rising tone for good offers, low tone for bad ones.
            AudioServicesPlaySystemSound(record.rating.stars >= 4 ? 1057 : (record.rating.stars <= 2 ? 1053 : 1104))
        }
        if settings.s.speakVerdicts {
            DispatchQueue.main.asyncAfter(deadline: .now() + (settings.s.chimes ? 0.35 : 0)) { [weak self] in
                guard let self else { return }
                self.speaker.say(record, details: self.settings.s.speakDetails)
            }
        }
    }

    /// Shows a made-up offer on the card so you can check the card and voice. Not saved.
    func simulateOffer() {
        let offer = ParsedOffer(platform: .uberEats, fare: 6.50, miles: 3.2, minutes: 21,
                                minutesEstimated: false, stops: 1, seenAt: Date())
        let record = OfferRecord(offer: offer, rating: Scorer.rate(offer, settings: settings), outcome: .pending)
        latest = record
        cardShowsOffer = true
        refreshCard()
        announce(record)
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
            cardShowsOffer = true
            refreshCard()
            announce(record)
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
        history.setRating(rec.rating, for: rec.id)
        refreshCard()
    }

    func refreshCard() {
        let waiting = isBroadcasting ? "Watching for offers…" : "Screen reading is off"
        pip.show(record: cardShowsOffer ? latest : nil, waitingText: waiting, costs: settings.s.costPerMile > 0)
    }
}
