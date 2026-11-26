import Foundation

struct Rating: Codable, Equatable {
    var perMile: Double
    var perHour: Double
    var perMileStars: Int
    var perHourStars: Int
    var stars: Int
    var isPeak: Bool

    var verdict: String {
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
        let peak = settings.isPeak(at: offer.seenAt)
        let std = peak ? settings.s.peak : settings.s.offPeak
        let perMile = offer.miles > 0 ? offer.fare / offer.miles : 0
        let perHour = offer.minutes > 0 ? offer.fare / (offer.minutes / 60) : 0
        let a = stars(perMile, minimum: std.minPerMile)
        let b = stars(perHour, minimum: std.minPerHour)
        // Overall: the average, but never more than one star above the weaker side.
        let avg = Int((Double(a + b) / 2).rounded(.down))
        let overall = min(avg, min(a, b) + 1)
        return Rating(perMile: perMile, perHour: perHour, perMileStars: a,
                      perHourStars: b, stars: max(1, overall), isPeak: peak)
    }
}
