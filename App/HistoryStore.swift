import Foundation

struct OfferRecord: Codable, Identifiable, Equatable {
    var offer: ParsedOffer
    var rating: Rating
    var outcome: OfferOutcome
    var id: UUID { offer.id }
}

/// Last 500 offers, saved on the phone only.
final class HistoryStore: ObservableObject {
    @Published private(set) var records: [OfferRecord] = []
    private let maxRecords = 500

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("offerHistory.json")
    }

    init() {
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([OfferRecord].self, from: data) {
            records = decoded
        }
    }

    func add(_ record: OfferRecord) {
        records.insert(record, at: 0)
        if records.count > maxRecords { records.removeLast(records.count - maxRecords) }
        save()
    }

    func setOutcome(_ outcome: OfferOutcome, for id: UUID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].outcome = outcome
        save()
    }

    func setRating(_ rating: Rating, for id: UUID) {
        guard let i = records.firstIndex(where: { $0.id == id }) else { return }
        records[i].rating = rating
        save()
    }

    func delete(_ id: UUID) {
        records.removeAll { $0.id == id }
        save()
    }

    func clearAll() { records = []; save() }

    func recordsOn(_ day: Date) -> [OfferRecord] {
        records.filter { Calendar.current.isDate($0.offer.seenAt, inSameDayAs: day) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) { try? data.write(to: url, options: .atomic) }
    }
}

struct DaySummary {
    var count = 0
    var accepted = 0
    var rejected = 0
    var avgFare = 0.0
    var avgPerMile = 0.0
    var avgPerHour = 0.0
    var avgStars = 0.0
    var acceptedEarnings = 0.0

    init(_ recs: [OfferRecord]) {
        count = recs.count
        guard count > 0 else { return }
        accepted = recs.filter { $0.outcome == .accepted }.count
        rejected = recs.filter { $0.outcome == .rejected }.count
        let n = Double(count)
        avgFare = recs.map(\.offer.fare).reduce(0, +) / n
        avgPerMile = recs.map(\.rating.perMile).reduce(0, +) / n
        avgPerHour = recs.map(\.rating.perHour).reduce(0, +) / n
        avgStars = Double(recs.map(\.rating.stars).reduce(0, +)) / n
        acceptedEarnings = recs.filter { $0.outcome == .accepted }.map(\.offer.fare).reduce(0, +)
    }
}
