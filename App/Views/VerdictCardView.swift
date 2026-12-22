import SwiftUI

/// The floating card. NOTE: it intentionally avoids writing "£" or "mi" next to
/// numbers, so the screen reader never mistakes this card for a new offer.
struct VerdictCardView: View {
    let record: OfferRecord?
    let waitingText: String
    var showNet = false

    var body: some View {
        ZStack {
            background
            if let record {
                content(record)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "eye.circle.fill").font(.system(size: 38))
                    Text(waitingText).font(.system(size: 20, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.9))
            }
        }
    }

    private var background: some View {
        let colors: [Color]
        switch record?.rating.stars ?? 0 {
        case 5: colors = [Color(red: 0.0, green: 0.55, blue: 0.25), Color(red: 0.0, green: 0.4, blue: 0.2)]
        case 4: colors = [Color(red: 0.15, green: 0.6, blue: 0.3), Color(red: 0.1, green: 0.45, blue: 0.25)]
        case 3: colors = [Color(red: 0.85, green: 0.6, blue: 0.0), Color(red: 0.7, green: 0.45, blue: 0.0)]
        case 1, 2: colors = [Color(red: 0.8, green: 0.15, blue: 0.15), Color(red: 0.6, green: 0.1, blue: 0.1)]
        default: colors = [Color(white: 0.2), Color(white: 0.1)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private func content(_ r: OfferRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                StarRow(count: r.rating.stars, size: 30)
                Spacer()
                if r.outcome != .pending {
                    Text(r.outcome == .accepted ? "ACCEPTED" : "NOT TAKEN")
                        .font(.system(size: 14, weight: .heavy))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.white.opacity(0.25), in: Capsule())
                }
            }
            Text(r.rating.verdict)
                .font(.system(size: 28, weight: .heavy))
                .lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 16) {
                metric(String(format: "%.2f", r.rating.perMile), "a mile", r.rating.perMileStars)
                metric(String(format: "%.2f", r.rating.perHour), "an hour", r.rating.perHourStars)
            }
            HStack(spacing: 6) {
                Text("\(r.rating.isPeak ? "Peak" : "Off-peak") · \(String(format: "%.2f", r.offer.fare)) for \(String(format: "%.1f", r.offer.miles)) / \(Int(r.offer.minutes))m\(r.offer.minutesEstimated ? "≈" : "")")
                if r.offer.stops > 1 {
                    Text("×\(r.offer.stops)").font(.system(size: 13, weight: .heavy))
                        .padding(.horizontal, 5).background(.white.opacity(0.25), in: Capsule())
                }
                if showNet, let n = r.rating.netPerHour {
                    Text("· keep \(String(format: "%.0f", n))/h")
                }
            }
            .font(.system(size: 14, weight: .medium))
            .lineLimit(1).minimumScaleFactor(0.7)
            .opacity(0.85)
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func metric(_ value: String, _ unit: String, _ stars: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 22, weight: .bold, design: .rounded))
                Text(unit).font(.system(size: 13, weight: .medium)).opacity(0.85)
            }
            StarRow(count: stars, size: 11)
        }
    }
}

struct StarRow: View {
    let count: Int
    var size: CGFloat = 14
    var body: some View {
        HStack(spacing: size * 0.15) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
            }
        }
    }
}
