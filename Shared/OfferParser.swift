import Foundation

/// Turns OCR'd screen text into an offer. Tuned for UK Uber Eats and Deliveroo
/// offer cards, e.g. Uber: "£6.74 incl. expected tip · 18 mins (3.4 mi) total"
/// Deliveroo: "£5.25 · 2.8 miles · Accept".
/// If the apps change their layout, this is the file to tweak.
enum OfferParser {

    // Default speed/stop assumptions used when no time is shown on the card.
    static var fallbackMph: Double = 12
    static var fallbackMinutesPerStop: Double = 5

    private static let offerCues = [
        "accept", "match", "new order", "new offer", "incl. expected", "expected tip",
        "deliveries", "delivery", "order from", "total", "decline", "confirm", "exclusive"
    ]

    private static let acceptedCues = [
        "head to", "heading to", "pick up order", "picking up", "confirm pickup",
        "arrived at", "i've arrived", "collect order", "go to restaurant", "navigate",
        "at restaurant", "order ready", "slide to", "pick up from", "go to", "arrive at",
        "start delivery", "complete delivery", "swipe to", "collect from"
    ]

    static func parse(lines: [String], at date: Date = Date()) -> ParsedOffer? {
        let text = lines.joined(separator: "\n")
        let lower = text.lowercased()

        guard offerCues.contains(where: { lower.contains($0) }) else { return nil }
        guard let fare = fare(in: text), let miles = miles(lines: lines) else { return nil }
        guard fare > 0.5, fare < 200, miles > 0, miles < 60 else { return nil }

        let stops = stopCount(in: lower)
        let platform = detectPlatform(lower)

        var minutes = minutesValue(lines: lines)
        var estimated = false
        if minutes == nil {
            minutes = (miles / max(fallbackMph, 1)) * 60 + Double(stops) * fallbackMinutesPerStop
            estimated = true
        }

        return ParsedOffer(platform: platform, fare: fare, miles: miles,
                           minutes: max(minutes ?? 1, 1), minutesEstimated: estimated,
                           stops: stops, seenAt: date)
    }

    static func looksAccepted(_ lowerText: String) -> Bool {
        acceptedCues.contains { lowerText.contains($0) }
    }

    /// True while the offer's Accept / Confirm / Match button is on screen.
    static func hasOfferButton(_ lowerText: String) -> Bool {
        !matches(#"\b(accept|confirm|match)\b(?!\s*(pick|deliver|drop|order|item|arriv|collect))"#,
                 in: lowerText).isEmpty
    }

    // MARK: - Pieces

    static func detectPlatform(_ lower: String) -> DeliveryPlatform {
        if lower.contains("deliveroo") || lower.contains("rider") { return .deliveroo }
        if lower.contains("uber") || lower.contains("expected tip") || lower.contains("match") { return .uberEats }
        return .unknown
    }

    /// Headline fare = biggest £ amount on the card (Uber shows the total incl. tip as the big number).
    static func fare(in text: String) -> Double? {
        let values = matches(#"£\s?(\d{1,3}(?:[.,]\d{1,2})?)"#, in: text).compactMap { m -> Double? in
            Double(m[1].replacingOccurrences(of: ",", with: "."))
        }
        return values.max()
    }

    /// Prefer a distance on a line that says "total"; otherwise the largest distance shown.
    static func miles(lines: [String]) -> Double? {
        func distances(_ s: String) -> [Double] {
            let lower = s.lowercased()
            let mi = matches(#"(\d+(?:[.,]\d+)?)\s*(?:mi\b|mile|miles\b)"#, in: lower)
                .compactMap { Double($0[1].replacingOccurrences(of: ",", with: ".")) }
            let km = matches(#"(\d+(?:[.,]\d+)?)\s*km\b"#, in: lower)
                .compactMap { Double($0[1].replacingOccurrences(of: ",", with: ".")).map { $0 * 0.621371 } }
            return mi + km
        }
        // Look at the "total" line and the one after it (OCR sometimes splits them)
        for (i, line) in lines.enumerated() where line.lowercased().contains("total") {
            if let d = distances(line).max() { return d }
            if i > 0, let d = distances(lines[i - 1]).max() { return d }
        }
        return lines.flatMap(distances).max()
    }

    static func minutesValue(lines: [String]) -> Double? {
        func mins(_ s: String) -> [Double] {
            let lower = s.lowercased()
            var out: [Double] = []
            for m in matches(#"(\d+)\s*(?:h|hr|hrs|hour|hours)\s*(\d+)?\s*(?:m|min|mins)?\b"#, in: lower) {
                let h = Double(m[1]) ?? 0
                let mm = m.count > 2 ? (Double(m[2]) ?? 0) : 0
                out.append(h * 60 + mm)
            }
            if out.isEmpty {
                out = matches(#"(\d+)\s*(?:min|mins|minutes)\b"#, in: lower).compactMap { Double($0[1]) }
            }
            return out
        }
        for line in lines where line.lowercased().contains("total") {
            if let m = mins(line).max(), m > 0 { return m }
        }
        return lines.flatMap(mins).filter { $0 > 0 && $0 < 300 }.max()
    }

    static func stopCount(in lower: String) -> Int {
        // "Delivery (2)" (Uber stacked orders), "2 deliveries", "2 orders", "2 drop-offs"
        if let m = matches(#"deliver(?:y|ies)\s*\((\d)\)"#, in: lower).first, let n = Int(m[1]) {
            return max(1, n)
        }
        if let m = matches(#"(\d)\s*(?:deliveries|orders|drop-?offs|stops)"#, in: lower).first, let n = Int(m[1]) {
            return max(1, n)
        }
        return 1
    }

    // MARK: - Regex helper (returns capture groups; missing groups are "")
    static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { r in
            (0..<r.numberOfRanges).map { i in
                let range = r.range(at: i)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }
}
