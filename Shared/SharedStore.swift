import Foundation

/// Bridge between the screen-reader extension and the app, via the App Group.
final class SharedStore {
    static let shared = SharedStore()

    static let offerNotification = "offercheck.newEvent"
    private let eventsFile = "events.json"
    private let maxEvents = 30
    private let lock = NSLock()

    /// Sideloading tools (Sideloadly/AltStore) often rename the App Group when they
    /// re-sign, so read the real one from the embedded provisioning profile first.
    let groupID: String = SharedStore.groupFromProvisioning()
        ?? (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String)
        ?? "group.com.elliot.offercheck"

    private static func groupFromProvisioning() -> String? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let raw = String(data: data, encoding: .isoLatin1),
              let start = raw.range(of: "<?xml"), let end = raw.range(of: "</plist>") else { return nil }
        let xml = String(raw[start.lowerBound..<end.upperBound])
        guard let plistData = xml.data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let ents = plist["Entitlements"] as? [String: Any],
              let groups = ents["com.apple.security.application-groups"] as? [String] else { return nil }
        let preferred = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String
        if let p = preferred, groups.contains(p) { return p }
        return groups.first { !$0.contains("*") }
    }

    var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    private var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    // MARK: Broadcasting flag
    var isBroadcasting: Bool {
        get { defaults.bool(forKey: "isBroadcasting") }
        set { defaults.set(newValue, forKey: "isBroadcasting") }
    }

    // MARK: Events (extension writes, app reads)
    func append(kind: OfferEvent.Kind, offer: ParsedOffer? = nil, offerID: UUID? = nil, outcome: OfferOutcome? = nil) {
        lock.lock(); defer { lock.unlock() }
        var events = readEventsUnlocked()
        let seq = (events.last?.seq ?? defaults.integer(forKey: "lastSeq")) + 1
        defaults.set(seq, forKey: "lastSeq")
        events.append(OfferEvent(seq: seq, kind: kind, offer: offer, offerID: offerID, outcome: outcome))
        if events.count > maxEvents { events.removeFirst(events.count - maxEvents) }
        writeEventsUnlocked(events)
        postDarwin(Self.offerNotification)
    }

    func events(after seq: Int) -> [OfferEvent] {
        lock.lock(); defer { lock.unlock() }
        return readEventsUnlocked().filter { $0.seq > seq }
    }

    private func readEventsUnlocked() -> [OfferEvent] {
        guard let url = containerURL?.appendingPathComponent(eventsFile),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([OfferEvent].self, from: data)) ?? []
    }

    private func writeEventsUnlocked(_ events: [OfferEvent]) {
        guard let url = containerURL?.appendingPathComponent(eventsFile),
              let data = try? JSONEncoder().encode(events) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Fallback settings shared with the extension
    func syncFallbacks(mph: Double, minutesPerStop: Double) {
        defaults.set(mph, forKey: "fallbackMph")
        defaults.set(minutesPerStop, forKey: "fallbackMinutesPerStop")
    }

    func loadFallbacksIntoParser() {
        let mph = defaults.double(forKey: "fallbackMph")
        let mps = defaults.double(forKey: "fallbackMinutesPerStop")
        if mph > 0 { OfferParser.fallbackMph = mph }
        if mps > 0 { OfferParser.fallbackMinutesPerStop = mps }
    }

    // MARK: Darwin notifications (cross-process ping, no payload)
    func postDarwin(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }
}
