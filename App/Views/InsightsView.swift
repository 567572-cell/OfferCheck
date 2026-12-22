import SwiftUI
import Charts

/// When are offers best? Built from your saved offers (last 500).
struct InsightsView: View {
    @EnvironmentObject var history: HistoryStore
    @State private var range = 30

    private var recs: [OfferRecord] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -range, to: Date()) ?? .distantPast
        return history.records.filter { $0.offer.seenAt >= cutoff }
    }

    struct Bucket: Identifiable {
        let id: Int
        let label: String
        let avgPerHour: Double
        let avgPerMile: Double
        let count: Int
    }

    private func buckets(_ key: (Date) -> Int, labels: (Int) -> String, range: ClosedRange<Int>) -> [Bucket] {
        let grouped = Dictionary(grouping: recs) { key($0.offer.seenAt) }
        return range.compactMap { k in
            guard let g = grouped[k], !g.isEmpty else { return nil }
            let n = Double(g.count)
            return Bucket(id: k, label: labels(k),
                          avgPerHour: g.map(\.rating.perHour).reduce(0, +) / n,
                          avgPerMile: g.map(\.rating.perMile).reduce(0, +) / n,
                          count: g.count)
        }
    }

    private var byHour: [Bucket] {
        buckets({ Calendar.current.component(.hour, from: $0) }, labels: { String(format: "%02d", $0) }, range: 0...23)
    }

    private var byWeekday: [Bucket] {
        let names = Calendar.current.shortWeekdaySymbols   // Sun first
        return buckets({ Calendar.current.component(.weekday, from: $0) }, labels: { names[$0 - 1] }, range: 1...7)
    }

    var body: some View {
        List {
            Section {
                Picker("Period", selection: $range) {
                    Text("7 days").tag(7); Text("30 days").tag(30); Text("All").tag(3650)
                }
                .pickerStyle(.segmented)
            }

            if recs.isEmpty {
                Text("No offers in this period yet.").foregroundStyle(.secondary)
            } else {
                Section("Summary") { summary }

                Section {
                    Chart(byHour) { b in
                        BarMark(x: .value("Hour", b.label), y: .value("£/hr", b.avgPerHour))
                            .foregroundStyle(.green.gradient)
                    }
                    .frame(height: 180)
                    if let best = byHour.filter({ $0.count >= 3 }).max(by: { $0.avgPerHour < $1.avgPerHour }) {
                        Text("Best hour: \(best.label):00 – avg \(Fmt.money(best.avgPerHour))/hr over \(best.count) offers")
                            .font(.footnote)
                    }
                } header: { Text("Average £/hour by time of day") }

                Section {
                    Chart(byWeekday) { b in
                        BarMark(x: .value("Day", b.label), y: .value("£/hr", b.avgPerHour))
                            .foregroundStyle(.blue.gradient)
                    }
                    .frame(height: 160)
                } header: { Text("Average £/hour by day") }
            }

            Section {
                if let url = exportCSV() {
                    ShareLink(item: url) { Label("Export all offers (CSV)", systemImage: "square.and.arrow.up") }
                }
            } footer: {
                Text("Opens in Excel, Google Sheets or Numbers.")
            }
        }
        .offerCheckNav("Insights")
    }

    private var summary: some View {
        let s = DaySummary(recs)
        let decided = s.accepted + s.rejected
        let taken = recs.filter { $0.outcome == .accepted }
        let takenPerHour = taken.isEmpty ? 0 : taken.map(\.rating.perHour).reduce(0, +) / Double(taken.count)
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(s.count) offers · avg \(Fmt.money(s.avgFare)) · \(Fmt.money(s.avgPerMile))/mi · \(Fmt.money(s.avgPerHour))/hr")
            if decided > 0 {
                Text("Accepted \(s.accepted) of \(decided) (\(Int(Double(s.accepted) / Double(decided) * 100))%) · earned \(Fmt.money(s.acceptedEarnings))")
            }
            if !taken.isEmpty {
                Text("Offers you accepted averaged \(Fmt.money(takenPerHour))/hr").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    private func exportCSV() -> URL? {
        var rows = ["date,time,platform,fare,miles,minutes,minutes_estimated,stops,per_mile,per_hour,net_pay,stars,peak,outcome"]
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter(); tf.dateFormat = "HH:mm"
        for r in history.records {
            let o = r.offer, g = r.rating
            rows.append([df.string(from: o.seenAt), tf.string(from: o.seenAt), o.platform.rawValue,
                         String(format: "%.2f", o.fare), String(format: "%.2f", o.miles),
                         String(format: "%.0f", o.minutes), o.minutesEstimated ? "yes" : "no", "\(o.stops)",
                         String(format: "%.2f", g.perMile), String(format: "%.2f", g.perHour),
                         g.netPay.map { String(format: "%.2f", $0) } ?? "",
                         "\(g.stars)", g.isPeak ? "peak" : "off-peak", r.outcome.rawValue].joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("OfferCheck-offers.csv")
        do { try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        return url
    }
}
