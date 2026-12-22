import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var history: HistoryStore
    @State private var day = Date()
    @State private var showAll = false
    @State private var confirmClear = false

    private var shown: [OfferRecord] { showAll ? history.records : history.recordsOn(day) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { InsightsView() } label: {
                        Label("Insights – best hours & export", systemImage: "chart.bar.xaxis")
                    }
                }
                Section {
                    Toggle("Show all (last 500)", isOn: $showAll)
                    if !showAll {
                        DatePicker("Day", selection: $day, displayedComponents: .date)
                    }
                }
                Section("Averages") { summary(DaySummary(shown)) }
                Section("Offers") {
                    if shown.isEmpty {
                        Text("No offers yet.").foregroundStyle(.secondary)
                    }
                    ForEach(shown) { rec in
                        OfferRow(rec: rec)
                            .swipeActions(edge: .leading) {
                                Button("Accepted") { history.setOutcome(.accepted, for: rec.id) }.tint(.green)
                                Button("Not taken") { history.setOutcome(.rejected, for: rec.id) }.tint(.orange)
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Delete", role: .destructive) { history.delete(rec.id) }
                            }
                    }
                }
            }
            .offerCheckNav("Offers")
            .toolbar {
                Button("Clear", role: .destructive) { confirmClear = true }
            }
            .confirmationDialog("Delete all saved offers?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) { history.clearAll() }
            }
        }
    }

    private func summary(_ s: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(s.count) offers · \(s.accepted) accepted · \(s.rejected) not taken")
                Spacer()
            }
            if s.count > 0 {
                Text("Avg fare \(Fmt.money(s.avgFare)) · \(Fmt.money(s.avgPerMile))/mi · \(Fmt.money(s.avgPerHour))/hr")
                HStack(spacing: 6) {
                    StarRow(count: Int(s.avgStars.rounded()), size: 12)
                    Text(String(format: "%.1f avg", s.avgStars)).font(.caption)
                }
                Text("Accepted earnings \(Fmt.money(s.acceptedEarnings))").font(.caption).foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }
}

struct OfferRow: View {
    let rec: OfferRecord
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Fmt.money(rec.offer.fare)).font(.headline)
                    Text(String(format: "%.1f mi · %d min%@", rec.offer.miles, Int(rec.offer.minutes),
                                rec.offer.minutesEstimated ? " (est)" : ""))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Text("\(Fmt.money(rec.rating.perMile))/mi · \(Fmt.money(rec.rating.perHour))/hr\(rec.offer.stops > 1 ? " · \(rec.offer.stops) drops" : "")\(rec.rating.netPay.map { " · keep \(Fmt.money($0))" } ?? "")")
                    .font(.caption)
                if let note = rec.rating.note {
                    Text(note).font(.caption2).foregroundStyle(.orange)
                }
                Text("\(rec.offer.platform.rawValue) · \(rec.rating.isPeak ? "Peak" : "Off-peak") · \(rec.offer.seenAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                StarRow(count: rec.rating.stars, size: 11).foregroundStyle(.yellow)
                outcomeBadge
            }
        }
    }

    @ViewBuilder private var outcomeBadge: some View {
        switch rec.outcome {
        case .accepted: Text("Accepted").font(.caption.bold()).foregroundStyle(.green)
        case .rejected: Text("Not taken").font(.caption.bold()).foregroundStyle(.orange)
        case .pending: Text("–").font(.caption).foregroundStyle(.secondary)
        }
    }
}
