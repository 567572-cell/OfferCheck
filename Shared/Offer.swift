import Foundation

enum DeliveryPlatform: String, Codable, CaseIterable, Identifiable {
    case uberEats = "Uber Eats"
    case deliveroo = "Deliveroo"
    case unknown = "Unknown"
    var id: String { rawValue }
}

enum OfferOutcome: String, Codable {
    case pending, accepted, rejected
}

/// An offer read off the screen. Deliberately holds NO addresses or raw text,
/// so nothing personal about customers is ever stored.
struct ParsedOffer: Codable, Equatable, Identifiable {
    var id = UUID()
    var platform: DeliveryPlatform
    var fare: Double          // £
    var miles: Double
    var minutes: Double       // total trip time
    var minutesEstimated: Bool
    var stops: Int
    var seenAt: Date

    func isSameOffer(as other: ParsedOffer) -> Bool {
        abs(fare - other.fare) < 0.01 &&
        abs(miles - other.miles) < 0.05 &&
        abs(seenAt.timeIntervalSince(other.seenAt)) < 120
    }
}

/// Events the extension sends to the app.
struct OfferEvent: Codable {
    enum Kind: String, Codable { case offer, outcome }
    var seq: Int
    var kind: Kind
    var offer: ParsedOffer?
    var offerID: UUID?
    var outcome: OfferOutcome?
}
