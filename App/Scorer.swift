import Foundation

struct Rating: Codable, Equatable {
    var perMile: Double
    var perHour: Double
    var perMileStars: Int
    var perHourStars: Int
    var stars: Int
    var isPeak: Bool
    // v3 (optional so older saved history still loads)
    var netPay: Double?        // fare minus running costs
    var netPerHour: Double?
    var note: String?          // why a rule capped the rating, e.g. "Too far"

    var verdict: String {
        if let note { return note }
        switch stars {
        case 5: return "Great – take it"
        case 4: return "Take it"
        case 3: return "Borderline"
        case 2: return "Below your minimum"
        default: return "Skip"
        }
    }
}

enum Scorer {
    /// Stars relative to your minimum: below 75% = 1, below min = 2, at min = 3,
    /// 15%+ over = 4, 35%+ over = 5.
    static func stars(_ value: Double, minimum: Double) -> Int {
        guard minimum > 0 else { return 5 }
        let r = value / minimum
        switch r {
        case ..<0.75: return 1
        case ..<1.0: return 2
        case ..<1.15: return 3
        case ..<1.35: return 4
        default: return 5
        }
    }

    static func rate(_ offer: ParsedOffer, settings: SettingsStore) -> Rating {
        let s = settings.s
        let peak = settings.isPeak(at: offer.seenAt)
        let std = peak ? s.peak : s.offPeak

        let hours = max(offer.minutes, 1) / 60
        let net = offer.fare - offer.miles * max(s.costPerMile, 0)
        let pay = s.rateAfterCosts ? net : offer.fare

        let perMile = offer.miles > 0 ? pay / offer.miles : 0
        let perHour = pay / hours
        let a = stars(perMile, minimum: std.minPerMile)
        let b = stars(perHour, minimum: std.minPerHour)
        // Overall: the average, but never more than one star above the weaker side.
        let avg = Int((Double(a + b) / 2).rounded(.down))
        var overall = max(1, min(avg, min(a, b) + 1))

        // Hard rules
        var note: String?
        if s.minFare > 0, offer.fare < s.minFare {
            overall = 1
            note = "Under your minimum fare"
        } else if s.maxMiles > 0, offer.miles > s.maxMiles {
            overall = 1
            note = "Too far"
        }

        return Rating(perMile: perMile, perHour: perHour, perMileStars: a, perHourStars: b,
                      stars: overall, isPeak: peak,
                      netPay: net, netPerHour: net / hours, note: note)
    }
}
